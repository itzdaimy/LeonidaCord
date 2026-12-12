#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <shellapi.h>
#include <tlhelp32.h>

#include "discord_presence.h"
#include "gameplay_activity.h"

#include <cerrno>
#include <chrono>
#include <cwchar>
#include <filesystem>
#include <format>
#include <fstream>
#include <limits>
#include <optional>
#include <string_view>
#include <thread>

namespace {

using namespace std::chrono_literals;
using Clock = std::chrono::steady_clock;
using leonidacord::DiscordPresence;
using leonidacord::GameplayActivity;
using leonidacord::GameplayState;
using leonidacord::PublishResult;
using leonidacord::Region;

constexpr std::uint64_t applicationId = 1580938487501168728;
constexpr char defaultArtworkKey[] = "cover";
constexpr std::uint64_t unixEpochFileTime = 116444736000000000;
constexpr std::uint64_t fileTimeTicksPerSecond = 10000000;
constexpr DWORD processAccess = PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE;
constexpr auto runnerStartupTimeout = 20s;
constexpr auto publishTimeout = 10s;
constexpr auto retryInterval = 5s;
constexpr auto refreshInterval = 15s;
constexpr auto detailsUpdateInterval = 5s;

struct CloseWinHandle {
    void operator()(HANDLE handle) const {
        if (handle != INVALID_HANDLE_VALUE) {
            CloseHandle(handle);
        }
    }
};

using WinHandle = std::unique_ptr<void, CloseWinHandle>;

struct LocalArguments {
    void operator()(wchar_t** argv) const {
        LocalFree(argv);
    }
};

struct Runner {
    WinHandle process;
    DWORD pid;
    std::uint64_t created;
};

struct Settings {
    std::string artworkKey = defaultArtworkKey;
    bool gameplayText = false;
};

struct UnmapGameplay {
    void operator()(LONG64* view) const { UnmapViewOfFile(view); }
};

using GameplayView = std::unique_ptr<LONG64, UnmapGameplay>;

void record(std::ostream& log, std::string_view message) {
    const auto now = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    log << std::format("{:%FT%T}Z {}\n", now, message) << std::flush;
}

std::string_view trimIniWhitespace(std::string_view text) {
    constexpr std::string_view whitespace = " \t\r";
    const auto first = text.find_first_not_of(whitespace);
    if (first == std::string_view::npos) {
        return {};
    }
    return text.substr(first, text.find_last_not_of(whitespace) - first + 1);
}

Settings readSettings(const std::filesystem::path& larpDirectory, std::ostream& log) {
    std::ifstream config(larpDirectory / "leonidacord.ini");
    Settings settings;
    for (std::string line; std::getline(config, line);) {
        std::string_view entry = line;
        if (entry.starts_with("\xEF\xBB\xBF")) {
            entry.remove_prefix(3);
        }
        entry = entry.substr(0, entry.find_first_of(";#"));
        const auto separator = entry.find('=');
        if (separator == std::string_view::npos) {
            continue;
        }
        const auto key = trimIniWhitespace(entry.substr(0, separator));
        const auto value = trimIniWhitespace(entry.substr(separator + 1));
        if (key == "image") {
            settings.artworkKey = value;
        } else if (key == "text") {
            settings.gameplayText = value == "on";
        }
    }

    if (settings.artworkKey != defaultArtworkKey && settings.artworkKey != "cover2") {
        record(log, "Invalid image in leonidacord.ini. Using cover.");
        settings.artworkKey = defaultArtworkKey;
    }
    return settings;
}

bool parsePositiveInteger(const wchar_t* text, std::uint64_t& value) {
    const std::wstring_view digits(text);
    if (digits.empty() || digits.find_first_not_of(L"0123456789") != std::wstring_view::npos) {
        return false;
    }

    errno = 0;
    value = std::wcstoull(text, nullptr, 10);
    return errno != ERANGE && value > 0;
}

std::uint64_t creationTime(HANDLE process) {
    FILETIME created{}, exited{}, kernel{}, user{};
    if (!GetProcessTimes(process, &created, &exited, &kernel, &user)) {
        return 0;
    }

    return (static_cast<std::uint64_t>(created.dwHighDateTime) << 32) | created.dwLowDateTime;
}

bool hasExpectedImage(HANDLE process, const std::filesystem::path& expected) {
    std::wstring image(32768, L'\0');
    auto size = static_cast<DWORD>(image.size());
    if (!QueryFullProcessImageNameW(process, 0, image.data(), &size)) {
        return false;
    }

    image.resize(size);
    std::error_code error;
    const auto actual = std::filesystem::canonical(image, error);
    return !error && CompareStringOrdinal(actual.c_str(), -1, expected.c_str(), -1, TRUE) == CSTR_EQUAL;
}

std::optional<Runner> findRunner(DWORD launcherId, std::uint64_t launcherCreated,
                                 const std::filesystem::path& expected) {
    WinHandle snapshot(CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0));
    if (!snapshot || snapshot.get() == INVALID_HANDLE_VALUE) {
        return std::nullopt;
    }

    PROCESSENTRY32W entry{};
    entry.dwSize = sizeof(entry);
    for (BOOL found = Process32FirstW(snapshot.get(), &entry); found;
         found = Process32NextW(snapshot.get(), &entry)) {
        if (entry.th32ParentProcessID != launcherId || _wcsicmp(entry.szExeFile, L"larp.exe") != 0) {
            continue;
        }

        WinHandle process(OpenProcess(processAccess, FALSE, entry.th32ProcessID));
        if (!process || !hasExpectedImage(process.get(), expected)) {
            continue;
        }

        const auto created = creationTime(process.get());
        if (created >= launcherCreated && WaitForSingleObject(process.get(), 0) == WAIT_TIMEOUT) {
            return Runner{std::move(process), entry.th32ProcessID, created};
        }
    }

    return std::nullopt;
}

std::optional<Runner> waitForRunner(HANDLE launcher, DWORD launcherId,
                                   std::uint64_t launcherCreated,
                                   const std::filesystem::path& expected) {
    const auto deadline = Clock::now() + runnerStartupTimeout;
    while (Clock::now() < deadline && WaitForSingleObject(launcher, 0) == WAIT_TIMEOUT) {
        if (auto runner = findRunner(launcherId, launcherCreated, expected)) {
            return runner;
        }
        WaitForSingleObject(launcher, 150);
    }
    return std::nullopt;
}

std::string gameplayDetails(GameplayActivity activity) {
    std::string_view movement;
    switch (activity.state) {
    case GameplayState::OnFoot: movement = "On foot"; break;
    case GameplayState::Walking: movement = "Walking"; break;
    case GameplayState::Running: movement = "Running"; break;
    case GameplayState::Driving: movement = "Driving"; break;
    case GameplayState::Passenger: movement = "Riding as a passenger"; break;
    case GameplayState::Swimming: movement = "Swimming"; break;
    case GameplayState::Motorcycling: movement = "Riding a motorcycle"; break;
    case GameplayState::Cycling: movement = "Cycling"; break;
    case GameplayState::Boating: movement = "Boating"; break;
    case GameplayState::Flying: movement = "Flying"; break;
    case GameplayState::InAircraft: movement = "In an aircraft"; break;
    case GameplayState::Loading: return "Loading";
    case GameplayState::Cutscene: return "In a cutscene";
    default: return {};
    }

    switch (activity.region) {
    case Region::ViceCity: return std::format("{} in Vice City", movement);
    case Region::ViceBeachOrKeys: return std::format("{} near Vice Beach / the Keys", movement);
    case Region::SouthCoast: return std::format("{} on the South Coast", movement);
    case Region::PortGellhorn: return std::format("{} in Port Gellhorn", movement);
    case Region::Highlands: return std::format("{} in the Leonida Highlands", movement);
    default: return std::string(movement);
    }
}

void followSession(const Runner& runner, const Settings& settings, std::ostream& log) {
    const auto start = (runner.created - unixEpochFileTime) / fileTimeTicksPerSecond;
    record(log, std::format("Attached to runner PID {}. Session start: {}.", runner.pid, start));

    WinHandle gameplayMapping;
    GameplayView gameplay;
    if (settings.gameplayText) {
        wchar_t name[64];
        leonidacord::gameplayMappingName(name, runner.pid);
        const auto mapping = CreateFileMappingW(INVALID_HANDLE_VALUE, nullptr, PAGE_READWRITE,
                                                0, sizeof(LONG64), name);
        const auto mappingError = GetLastError();
        gameplayMapping.reset(mapping);
        if (gameplayMapping && mappingError != ERROR_ALREADY_EXISTS) {
            gameplay.reset(static_cast<LONG64*>(MapViewOfFile(gameplayMapping.get(), FILE_MAP_WRITE,
                                                               0, 0, sizeof(LONG64))));
        }
    }

    std::unique_ptr<DiscordPresence> presence;
    std::shared_ptr<const PublishResult> pending;
    auto nextAction = Clock::now();
    auto nextDetailsUpdate = nextAction;
    GameplayActivity sentActivity;
    bool published = false;
    bool retrying = false;

    while (WaitForSingleObject(runner.process.get(), 0) == WAIT_TIMEOUT) {
        if (presence) {
            presence->poll();
        }
        const auto now = Clock::now();

        if (pending && (pending->state != PublishResult::State::Pending || now >= nextAction)) {
            if (pending->state == PublishResult::State::Published) {
                if (!published) {
                    record(log, "Discord acknowledged Rich Presence.");
                }
                published = true;
                retrying = false;
                nextAction = now + refreshInterval;
            } else {
                if (!retrying) {
                    const auto reason = pending->error.empty()
                        ? "Discord did not acknowledge the activity"
                        : pending->error;
                    record(log, std::format("Discord RPC unavailable. Retrying. {}", reason));
                }
                published = false;
                retrying = true;
                presence.reset();
                nextAction = now + retryInterval;
            }
            pending.reset();
        }

        const auto activity = leonidacord::readGameplay(gameplay.get());
        const bool updateDetails = published && activity != sentActivity && now >= nextDetailsUpdate;
        if (!pending && (now >= nextAction || updateDetails)) {
            if (!presence) {
                presence = std::make_unique<DiscordPresence>(applicationId, settings.artworkKey, start);
            }
            pending = presence->publish(gameplayDetails(activity));
            sentActivity = activity;
            nextDetailsUpdate = now + detailsUpdateInterval;
            nextAction = now + publishTimeout;
        }

        if (WaitForSingleObject(runner.process.get(), 100) != WAIT_TIMEOUT) {
            break;
        }
    }

    if (presence) {
        presence->clear();
        const auto deadline = Clock::now() + 1s;
        while (Clock::now() < deadline) {
            presence->poll();
            std::this_thread::sleep_for(50ms);
        }
    }

    record(log, "Runner session ended. Discord activity released.");
}

int run(wchar_t** argv, std::ostream& log) {
    std::uint64_t launcherId = 0;
    std::uint64_t launcherCreated = 0;
    if (!parsePositiveInteger(argv[1], launcherId) || launcherId > std::numeric_limits<DWORD>::max() ||
        !parsePositiveInteger(argv[2], launcherCreated) || launcherCreated < unixEpochFileTime) {
        record(log, "Invalid launcher process identity.");
        return 2;
    }

    std::error_code pathError;
    const std::filesystem::path runnerPath(argv[3]);
    const auto expected = std::filesystem::canonical(runnerPath, pathError);
    if (pathError) {
        record(log, "Configured Larp executable is unavailable.");
        return 2;
    }

    const auto parentId = static_cast<DWORD>(launcherId);
    WinHandle launcher(OpenProcess(processAccess, FALSE, parentId));
    if (!launcher || creationTime(launcher.get()) != launcherCreated) {
        record(log, "The original Larp launcher process is unavailable.");
        return 1;
    }

    auto runner = waitForRunner(launcher.get(), parentId, launcherCreated, expected);
    if (!runner) {
        record(log, "Matching Larp runner did not start before the launcher exited or the wait expired.");
        return 1;
    }

    const auto mutexName = L"Local\\LeonidaCord-" + std::to_wstring(applicationId);
    WinHandle instance(CreateMutexW(nullptr, FALSE, mutexName.c_str()));
    const auto mutexError = GetLastError();
    if (!instance || mutexError == ERROR_ALREADY_EXISTS) {
        record(log, "Presence is already managed or the session guard could not be created.");
        return instance ? 0 : 1;
    }

    const auto settings = readSettings(runnerPath.parent_path().parent_path(), log);
    record(log, std::format("Discord image: {}.", settings.artworkKey));
    followSession(*runner, settings, log);
    return 0;
}

}  // namespace

int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int) {
    int argc = 0;
    std::unique_ptr<wchar_t*, LocalArguments> argv(CommandLineToArgvW(GetCommandLineW(), &argc));
    if (!argv || argc != 4) {
        return 2;
    }

    const auto directory = std::filesystem::path(argv.get()[0]).parent_path();
    std::ofstream log(directory / "LeonidaCord.log", std::ios::app);
    try {
        return run(argv.get(), log);
    } catch (const std::exception& error) {
        record(log, std::format("Presence stopped: {}", error.what()));
        return 1;
    }
}

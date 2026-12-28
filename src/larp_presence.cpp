#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <shellapi.h>
#include <tlhelp32.h>

#include "discord_presence.h"
#include "presence_settings.h"

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <cwchar>
#include <filesystem>
#include <format>
#include <fstream>
#include <limits>
#include <optional>
#include <sstream>
#include <string_view>
#include <thread>

namespace {

using namespace std::chrono_literals;
using Clock = std::chrono::steady_clock;
using leonidacord::ConsoleArtwork;
using leonidacord::DiscordPresence;
using leonidacord::GameplayActivity;
using leonidacord::GameplaySnapshot;
using leonidacord::GameplayText;
using leonidacord::GameplayVersion;
using leonidacord::PresenceSettings;
using leonidacord::PublishResult;
using leonidacord::leonidaCordAppId;

constexpr std::uint64_t unixEpochFileTime = 116444736000000000;
constexpr std::uint64_t fileTimeTicksPerSecond = 10000000;
constexpr DWORD processAccess = PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE;
constexpr auto runnerStartupTimeout = 20s;
constexpr auto handoverTimeout = 5s;
constexpr auto publishTimeout = 10s;
constexpr auto retryInterval = 5s;
constexpr auto refreshInterval = 15s;
constexpr auto detailsUpdateInterval = 5s;
constexpr auto settingsCheckInterval = 1s;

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

struct ModLauncher {
    std::wstring_view mode;
    const char* name;
    std::wstring_view runner;
    std::wstring_view runnerFolder;
};

constexpr ModLauncher modLaunchers[] = {
    {L"--vodka", "Vodka", L"vodka.exe", L""},
    {L"--lmb", "LarpMoreBetter", L"larp", L"bin"},
    {L"--tequila", "Tequila", L"tequila.exe", L"native"},
};

struct UnmapGameplay {
    void operator()(void* view) const { UnmapViewOfFile(view); }
};

template <typename Sample>
struct GameplayMapping {
    WinHandle handle;
    std::unique_ptr<Sample, UnmapGameplay> sample;
};

class SettingsWatch {
public:
    explicit SettingsWatch(std::filesystem::path path) : path_(std::move(path)), loaded_(modified()), seen_(loaded_) {}

    bool changed() {
        const auto current = modified();
        const bool settled = current && current == seen_;
        seen_ = current;
        if (!settled || current == loaded_) {
            return false;
        }
        loaded_ = current;
        return true;
    }

private:
    std::optional<std::filesystem::file_time_type> modified() const {
        std::error_code error;
        const auto time = std::filesystem::last_write_time(path_, error);
        return error ? std::nullopt : std::optional(time);
    }

    std::filesystem::path path_;
    std::optional<std::filesystem::file_time_type> loaded_;
    std::optional<std::filesystem::file_time_type> seen_;
};

void record(std::ostream& log, std::string_view message) {
    const auto now = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    log << std::format("{:%FT%T}Z {}\n", now, message) << std::flush;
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

template <typename Sample>
GameplayMapping<Sample> createGameplayMapping(DWORD pid, GameplayVersion version) {
    wchar_t name[64];
    leonidacord::gameplayMappingName(name, pid, version);
    const auto handle = CreateFileMappingW(INVALID_HANDLE_VALUE, nullptr, PAGE_READWRITE, 0, sizeof(Sample), name);
    const auto error = GetLastError();
    WinHandle mapping(handle);
    if (!mapping || error == ERROR_ALREADY_EXISTS) {
        return {};
    }
    std::unique_ptr<Sample, UnmapGameplay> sample(
        static_cast<Sample*>(MapViewOfFile(handle, FILE_MAP_WRITE, 0, 0, sizeof(Sample))));
    return {std::move(mapping), std::move(sample)};
}

struct GameplayFeed {
    GameplayMapping<GameplaySnapshot> current;
    GameplayMapping<LONG64> packed;
    GameplayMapping<LONG64> legacy;

    void apply(const PresenceSettings& settings, DWORD pid) {
        if (!settings.gameplayText) {
            *this = {};
            return;
        }
        if (!current.sample) {
            current = createGameplayMapping<GameplaySnapshot>(pid, GameplayVersion::Current);
        }
        if (!packed.sample) {
            packed = createGameplayMapping<LONG64>(pid, GameplayVersion::Packed);
        }
        if (!legacy.sample) {
            legacy = createGameplayMapping<LONG64>(pid, GameplayVersion::Legacy);
        }
        if (current.sample) {
            InterlockedExchange(&current.sample->acceptMods, settings.showMods);
        }
    }

    GameplayActivity read() const {
        auto sample = leonidacord::readSnapshot(current.sample.get());
        if (!sample) {
            sample = leonidacord::readGameplay(packed.sample.get(), GameplayVersion::Packed);
        }
        if (!sample) {
            sample = leonidacord::readGameplay(legacy.sample.get(), GameplayVersion::Legacy);
        }
        return sample.value_or(GameplayActivity{});
    }
};

PresenceSettings loadSettings(const std::filesystem::path& path, std::ostream& log) {
    std::ostringstream warnings;
    auto settings = leonidacord::readPresenceSettings(path, warnings);
    std::istringstream messages(warnings.str());
    for (std::string message; std::getline(messages, message);) {
        record(log, message);
    }
    const auto artwork = settings.gameProfile ? (settings.consoleArtwork == ConsoleArtwork::Ps5 ? "PS5" : "Xbox")
        : settings.artworkKey.empty() ? "off" : settings.artworkKey;
    record(log, std::format("Discord image: {}.", artwork));
    return settings;
}

bool sameCard(const PresenceSettings& left, const PresenceSettings& right) {
    return left.gameProfile == right.gameProfile && left.timer == right.timer && left.artworkKey == right.artworkKey &&
           leonidacord::selectDiscordCard(left, left.gameProfile) == leonidacord::selectDiscordCard(right, right.gameProfile);
}

void followSession(const Runner& runner, const std::filesystem::path& settingsPath, std::ostream& log) {
    SettingsWatch settingsWatch(settingsPath);
    auto settings = loadSettings(settingsPath, log);
    const auto start = (runner.created - unixEpochFileTime) / fileTimeTicksPerSecond;
    record(log, std::format("Attached to runner PID {}. Session start: {}.", runner.pid, start));
    bool useGameProfile = settings.gameProfile;
    if (useGameProfile) {
        record(log, "Using the GTA VI catalog ID for Discord presence.");
    }

    GameplayFeed gameplay;
    gameplay.apply(settings, runner.pid);

    std::unique_ptr<DiscordPresence> presence;
    std::shared_ptr<const PublishResult> pending;
    auto nextAction = Clock::now();
    auto nextDetailsUpdate = nextAction;
    auto nextSettingsCheck = nextAction + settingsCheckInterval;
    GameplayActivity lastSample;
    GameplayText gameplayText;
    GameplayText sentText;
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
                const bool fallback = useGameProfile && pending->rejected;
                if (fallback) {
                    useGameProfile = false;
                    record(log, "Discord rejected the GTA VI catalog activity. Switching to LeonidaCord.");
                } else if (!retrying) {
                    const auto reason = pending->error.empty()
                        ? "Discord did not acknowledge the activity"
                        : pending->error;
                    record(log, std::format("Discord RPC unavailable. Retrying. {}", reason));
                }
                published = false;
                retrying = !fallback;
                presence.reset();
                nextAction = fallback ? now : now + retryInterval;
            }
            pending.reset();
        }

        bool reloaded = false;
        if (now >= nextSettingsCheck) {
            nextSettingsCheck = now + settingsCheckInterval;
            if (settingsWatch.changed()) {
                record(log, "Settings changed. Reloading leonidacord.ini.");
                auto updated = loadSettings(settingsPath, log);
                if (!sameCard(settings, updated)) {
                    if (presence) {
                        presence->clear();
                    }
                    presence.reset();
                    pending.reset();
                    published = false;
                    retrying = false;
                    useGameProfile = updated.gameProfile;
                    nextAction = now;
                }
                settings = std::move(updated);
                gameplay.apply(settings, runner.pid);
                reloaded = true;
            }
        }

        const auto activity = gameplay.read();
        if (activity != lastSample || reloaded) {
            if (activity.mod.id != lastSample.mod.id && !activity.mod.id.empty() && settings.showMods) {
                record(log, std::format("Showing text from mod '{}'.", activity.mod.id.view()));
            }
            gameplayText = leonidacord::formatGameplay(activity, settings);
            lastSample = activity;
        }

        const bool updateDetails = published && gameplayText != sentText && now >= nextDetailsUpdate;
        if (!pending && (now >= nextAction || updateDetails)) {
            if (!presence) {
                const auto card = leonidacord::selectDiscordCard(settings, useGameProfile);
                presence = std::make_unique<DiscordPresence>(card.applicationId, card.artwork, settings.timer ? start : 0);
            }
            pending = presence->publish(gameplayText.details, gameplayText.state, gameplayText.icon, gameplayText.iconText);
            sentText = gameplayText;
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

int managePresence(const Runner& runner, const std::filesystem::path& directory, std::ostream& log) {
    const auto mutexName = L"Local\\LeonidaCord-" + std::to_wstring(leonidaCordAppId);
    const auto deadline = Clock::now() + handoverTimeout;
    WinHandle instance(CreateMutexW(nullptr, FALSE, mutexName.c_str()));
    auto mutexError = GetLastError();
    while (instance && mutexError == ERROR_ALREADY_EXISTS && Clock::now() < deadline) {
        instance.reset();
        std::this_thread::sleep_for(200ms);
        instance.reset(CreateMutexW(nullptr, FALSE, mutexName.c_str()));
        mutexError = GetLastError();
    }
    if (!instance || mutexError == ERROR_ALREADY_EXISTS) {
        record(log, "Presence is already managed or the session guard could not be created.");
        return instance ? 0 : 1;
    }

    followSession(runner, directory / "leonidacord.ini", log);
    return 0;
}

int runLarp(wchar_t** argv, bool nativeIdentity, std::ostream& log) {
    std::uint64_t launcherId = 0;
    std::uint64_t expectedCreation = 0;
    if (!parsePositiveInteger(argv[nativeIdentity ? 2 : 1], launcherId) ||
        launcherId > std::numeric_limits<DWORD>::max() ||
        (!nativeIdentity && (!parsePositiveInteger(argv[2], expectedCreation) || expectedCreation < unixEpochFileTime))) {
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
    const auto launcherCreated = launcher ? creationTime(launcher.get()) : 0;
    if (launcherCreated < unixEpochFileTime ||
        (nativeIdentity ? launcherCreated > creationTime(GetCurrentProcess()) : launcherCreated != expectedCreation)) {
        record(log, "The original Larp launcher process is unavailable.");
        return 1;
    }

    auto runner = waitForRunner(launcher.get(), parentId, launcherCreated, expected);
    if (!runner) {
        record(log, "Matching Larp runner did not start before the launcher exited or the wait expired.");
        return 1;
    }

    return managePresence(*runner, runnerPath.parent_path().parent_path(), log);
}

std::filesystem::path launcherFolder(const ModLauncher& launcher, const std::filesystem::path& runnerPath) {
    const auto folder = runnerPath.parent_path();
    return _wcsicmp(folder.filename().c_str(), launcher.runnerFolder.data()) == 0 ? folder.parent_path() : folder;
}

int runModdedLauncher(wchar_t** argv, const ModLauncher& launcher, std::ostream& log) {
    std::uint64_t id = 0;
    std::uint64_t created = 0;
    if (!parsePositiveInteger(argv[2], id) || id > std::numeric_limits<DWORD>::max() ||
        !parsePositiveInteger(argv[3], created) || created < unixEpochFileTime) {
        record(log, std::format("Invalid {} runner process identity.", launcher.name));
        return 2;
    }

    std::error_code pathError;
    const std::filesystem::path runnerPath(argv[4]);
    const auto expected = std::filesystem::canonical(runnerPath, pathError);
    const auto runnerName = runnerPath.filename();
    if (pathError || _wcsnicmp(runnerName.c_str(), launcher.runner.data(), launcher.runner.size()) != 0) {
        record(log, std::format("Configured {} executable is unavailable.", launcher.name));
        return 2;
    }

    const auto pid = static_cast<DWORD>(id);
    WinHandle process(OpenProcess(processAccess, FALSE, pid));
    if (!process || creationTime(process.get()) != created || !hasExpectedImage(process.get(), expected) ||
        WaitForSingleObject(process.get(), 0) != WAIT_TIMEOUT) {
        record(log, std::format("The original {} runner process is unavailable.", launcher.name));
        return 1;
    }

    const Runner runner{std::move(process), pid, created};
    return managePresence(runner, launcherFolder(launcher, runnerPath), log);
}

}  // namespace

int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int) {
    int argc = 0;
    std::unique_ptr<wchar_t*, LocalArguments> argv(CommandLineToArgvW(GetCommandLineW(), &argc));
    if (!argv) {
        return 2;
    }
    const std::wstring_view mode = argc > 1 ? argv.get()[1] : L"";
    const auto launcher = std::ranges::find(modLaunchers, mode, &ModLauncher::mode);
    const bool modded = launcher != std::end(modLaunchers);
    if (argc != (modded ? 5 : 4)) {
        return 2;
    }

    const auto directory = std::filesystem::path(argv.get()[0]).parent_path();
    std::ofstream log(directory / "LeonidaCord.log", std::ios::app);
    try {
        return modded ? runModdedLauncher(argv.get(), *launcher, log)
                      : runLarp(argv.get(), mode == L"--larp", log);
    } catch (const std::exception& error) {
        record(log, std::format("Presence stopped: {}", error.what()));
        return 1;
    }
}

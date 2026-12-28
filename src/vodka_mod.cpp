#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <shellapi.h>

#include <cstdint>
#include <cstdio>
#include <cwchar>
#include <filesystem>
#include <memory>
#include <string>
#include <string_view>

namespace {

std::filesystem::path modulePath(HMODULE module) {
    std::wstring path(32768, L'\0');
    const auto length = GetModuleFileNameW(module, path.data(), static_cast<DWORD>(path.size()));
    if (length == 0 || length >= path.size()) {
        return {};
    }
    path.resize(length);
    return std::filesystem::path(path);
}

std::filesystem::path runnerPath() {
    std::wstring path(32768, L'\0');
    auto length = static_cast<DWORD>(path.size());
    if (!QueryFullProcessImageNameW(GetCurrentProcess(), 0, path.data(), &length)) {
        return {};
    }
    path.resize(length);
    return std::filesystem::path(path);
}

DWORD WINAPI startCompanion(void* module) noexcept {
    try {
        int argc = 0;
        const auto freeArguments = [](wchar_t** argv) { LocalFree(argv); };
        const std::unique_ptr<wchar_t*, decltype(freeArguments)> argv(
            CommandLineToArgvW(GetCommandLineW(), &argc), freeArguments);
        const auto runner = runnerPath();
        const bool tequila = _wcsicmp(runner.filename().c_str(), L"tequila.exe") == 0;
        if (!tequila && (!argv || argc < 3 || std::wstring_view(argv.get()[1]) != L"run" ||
            _wcsicmp(std::filesystem::path(argv.get()[2]).filename().c_str(),
                     L"game_scarlett_master.exe") != 0)) {
            return 0;
        }

        auto config = modulePath(static_cast<HMODULE>(module));
        FILETIME created{}, exited{}, kernel{}, user{};
        if (runner.empty() || config.empty() ||
            !GetProcessTimes(GetCurrentProcess(), &created, &exited, &kernel, &user)) {
            std::fputs("LeonidaCord: Could not identify the game session.\n", stderr);
            return 1;
        }
        config.replace_extension(L".ini");
        std::wstring companion(32768, L'\0');
        const auto length = GetPrivateProfileStringW(L"LeonidaCord", L"Companion", L"",
            companion.data(), static_cast<DWORD>(companion.size()), config.c_str());
        companion.resize(length);
        if (length >= 32767 || !std::filesystem::path(companion).is_absolute()) {
            std::fputs("LeonidaCord: Run Setup to restore the launcher integration.\n", stderr);
            return 1;
        }

        const auto timestamp = (static_cast<std::uint64_t>(created.dwHighDateTime) << 32) |
            created.dwLowDateTime;
        const bool vodka = _wcsicmp(runner.filename().c_str(), L"vodka.exe") == 0;
        const auto mode = tequila ? L"--tequila " : vodka ? L"--vodka " : L"--lmb ";
        auto command = L"\"" + companion + L"\" " + mode + std::to_wstring(GetCurrentProcessId()) +
            L" " + std::to_wstring(timestamp) + L" \"" + runner.native() + L"\"";
        const auto directory = std::filesystem::path(companion).parent_path();
        STARTUPINFOW startup{};
        startup.cb = sizeof(startup);
        PROCESS_INFORMATION process{};
        if (!CreateProcessW(companion.c_str(), command.data(), nullptr, nullptr, FALSE, 0,
                            nullptr, directory.c_str(), &startup, &process)) {
            std::fprintf(stderr, "LeonidaCord: Could not start its companion (Windows error %lu).\n",
                         GetLastError());
            return 1;
        }
        CloseHandle(process.hThread);
        CloseHandle(process.hProcess);
        return 0;
    } catch (...) {
        std::fputs("LeonidaCord: Could not start its launcher integration.\n", stderr);
        return 1;
    }
}

} 

BOOL WINAPI DllMain(HINSTANCE module, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) {
        if (const auto thread = CreateThread(nullptr, 0, startCompanion, module, 0, nullptr)) {
            CloseHandle(thread);
        }
    }
    return TRUE;
}

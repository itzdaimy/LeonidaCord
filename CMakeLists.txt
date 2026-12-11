cmake_minimum_required(VERSION 3.21)
project(LeonidaCord LANGUAGES CXX)

set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

if(NOT WIN32 OR NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
    message(FATAL_ERROR "LeonidaCord requires 64-bit Windows.")
endif()

add_library(LeonidaCordDiscord STATIC src/discord_presence.cpp)
target_compile_features(LeonidaCordDiscord PUBLIC cxx_std_20)

add_executable(LeonidaCordPresence src/presence.cpp)
target_link_libraries(LeonidaCordPresence PRIVATE LeonidaCordDiscord)

add_executable(LeonidaCord WIN32 src/larp_presence.cpp)
target_link_libraries(LeonidaCord PRIVATE LeonidaCordDiscord shell32)

set(LEONIDACORD_VISE_SDK "" CACHE PATH "Optional VISE SDK directory containing include/vise_game.hpp")
if(LEONIDACORD_VISE_SDK)
    set(vise_include "${LEONIDACORD_VISE_SDK}/include")
    if(NOT EXISTS "${vise_include}/vise_game.hpp")
        message(FATAL_ERROR "LEONIDACORD_VISE_SDK must point to a VISE SDK directory with include/vise_game.hpp.")
    endif()
    add_library(LeonidaCordVise MODULE src/vise_gameplay.cpp)
    target_compile_features(LeonidaCordVise PRIVATE cxx_std_20)
    target_include_directories(LeonidaCordVise PRIVATE "${vise_include}")
    set_target_properties(LeonidaCordVise PROPERTIES PREFIX "" SUFFIX ".asi")
endif()

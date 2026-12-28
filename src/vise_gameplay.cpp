#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include "areas.h"
#include "gameplay_activity.h"
#include "mod_events.h"

#include <vise_game.hpp>

#include <cmath>

namespace {

using leonidacord::AreaLabel;
using leonidacord::GameplayActivity;
using leonidacord::GameplaySnapshot;
using leonidacord::GameplayState;
using leonidacord::GameplayVersion;
using leonidacord::Character;
using leonidacord::Location;
using leonidacord::Place;
using leonidacord::PlaceName;
using leonidacord::Region;
using vise::game::NativeInvoker;
namespace natives = vise::natives;

// GTA VI 1.0.2.1 eVehicleClass table.
enum class VehicleClass : std::int32_t {
    Motorcycle = 8,
    Bicycle = 13,
    Boat = 14,
    Helicopter = 15,
    Plane = 16,
};

constexpr ULONGLONG combatWindow = 8000;

struct MappedView {
    explicit MappedView(const wchar_t* name, std::size_t size)
        : mapping(OpenFileMappingW(FILE_MAP_ALL_ACCESS, FALSE, name)),
          address(mapping ? MapViewOfFile(mapping, FILE_MAP_ALL_ACCESS, 0, 0, size) : nullptr) {}
    ~MappedView() {
        if (address) {
            UnmapViewOfFile(address);
        }
        if (mapping) {
            CloseHandle(mapping);
        }
    }
    MappedView(const MappedView&) = delete;
    MappedView& operator=(const MappedView&) = delete;

    HANDLE mapping;
    void* address;
};

vise_handle_t tick{};
ULONGLONG nextSample = 0;
ULONGLONG lastShot = 0;
bool sharing = false;
bool announced = false;
wchar_t mappingName[64]{};
wchar_t packedMappingName[64]{};
wchar_t legacyMappingName[64]{};
leonidacord::AreaMap areas;
leonidacord::ModEvents modEvents(areas);
Location location;
Location nextLocation;

Region findRegion(vise::Vec3 position) {
    const auto [x, y, z] = position;
    if (!(x >= -10156.0f && x <= 4712.0f && y >= -8574.0f && y <= 10742.0f) ||
        !std::isfinite(z) || (x == 0.0f && y == 0.0f && z == 0.0f)) {
        return Region::Unknown;
    }
    if ((y <= -4500.0f && x >= -4500.0f) || (x >= 0.0f && y >= -4500.0f && y <= 2500.0f)) {
        return Region::ViceBeachOrKeys;
    }
    if (y < -2200.0f) {
        return Region::SouthCoast;
    }
    if (x <= -5600.0f) {
        return Region::PortGellhorn;
    }
    return y >= 2400.0f ? Region::Highlands : Region::ViceCity;
}

void updateLocation(vise::Vec3 position, bool acceptMods) {
    const auto found = areas.find(position.x, position.y, acceptMods);
    if (location == Location{} || found == nextLocation) {
        location = found;
    }
    nextLocation = found;
}

PlaceName placeName(const AreaLabel& label, std::string_view preposition = {}) {
    PlaceName place;
    place.name = label.name;
    if (preposition.empty() || label.prefix.empty()) {
        place.prefix = label.prefix;
    } else {
        place.prefix = std::string(preposition) + (label.prefix.ends_with(" the") ? " the" : "");
    }
    return place;
}

Place describePlace(GameplayState state) {
    const bool airborne = state == GameplayState::Flying || state == GameplayState::Skydiving;
    const bool swimming = state == GameplayState::Swimming || state == GameplayState::Diving;
    const bool afloat = swimming || state == GameplayState::Boating;
    const std::string_view preposition = airborne ? "over" : "";

    Place place{
        .city = placeName(location.city, preposition),
        .county = placeName(location.county, preposition),
    };
    if (!location.custom.name.empty()) {
        place.area = placeName(location.custom, preposition);
    } else if (afloat && !location.water.name.empty()) {
        place.area = placeName(location.water, swimming ? "in" : "");
        place.standalone = true;
    } else if (!airborne) {
        place.area = placeName(location.neighborhood);
    } else if (location.city.name.empty()) {
        place.area = placeName(location.water, preposition);
        place.standalone = true;
    }
    return place;
}

GameplayState findOnFootState(NativeInvoker native, vise::NativeHandle ped, GameplayState movement) {
    const auto now = GetTickCount64();
    if ((lastShot != 0 && now - lastShot < combatWindow) ||
        native.call<bool>(natives::PED::IS_PED_IN_MELEE_COMBAT, ped)) {
        return GameplayState::Fighting;
    }
    if (native.call<bool>(natives::PED::IS_PED_RUNNING_MOBILE_PHONE_TASK, ped, false)) {
        return GameplayState::OnPhone;
    }
    const auto interior = native.call<std::int32_t>(natives::INTERIOR::GET_INTERIOR_FROM_ENTITY, ped);
    if (interior > 0 && native.call<bool>(natives::INTERIOR::IS_VALID_INTERIOR, interior)) {
        return GameplayState::Indoors;
    }
    return movement;
}

void watchForShots(NativeInvoker native) {
    const auto ped = native.call<vise::NativeHandle>(natives::PLAYER::PLAYER_PED_ID);
    if (ped.valid() && native.call<bool>(natives::PED::IS_PED_SHOOTING, ped)) {
        lastShot = GetTickCount64();
    }
}

GameplayState findDrivingState(NativeInvoker native, vise::NativeHandle vehicle) {
    const auto vehicleClass = native.try_call<std::int32_t>(natives::VEHICLE::GET_VEHICLE_CLASS, vehicle);
    switch (static_cast<VehicleClass>(vehicleClass.value_or(-1))) {
    case VehicleClass::Motorcycle: return GameplayState::Motorcycling;
    case VehicleClass::Bicycle: return GameplayState::Cycling;
    case VehicleClass::Boat: return GameplayState::Boating;
    case VehicleClass::Helicopter:
    case VehicleClass::Plane:
        return native.call<bool>(natives::ENTITY::IS_ENTITY_IN_AIR, vehicle)
            ? GameplayState::Flying : GameplayState::InAircraft;
    default: return GameplayState::Driving;
    }
}

void sampleMovement(NativeInvoker native, vise::NativeHandle ped, GameplayActivity& activity) {
    const auto inVehicle = native.try_call<bool>(natives::PED::IS_PED_IN_ANY_VEHICLE,
                                                 ped, false, false, false);
    if (!inVehicle) {
        return;
    }
    if (*inVehicle) {
        const auto vehicle = native.call<vise::NativeHandle>(natives::PED::GET_VEHICLE_PED_IS_USING,
                                                             ped, false);
        if (!vehicle.valid()) {
            return;
        }
        const auto driver = native.try_call<vise::NativeHandle>(natives::VEHICLE::GET_PED_IN_VEHICLE_SEAT,
                                                                vehicle, std::int32_t{-1});
        if (driver) {
            activity.state = driver->lo == ped.lo && driver->hi == ped.hi
                ? findDrivingState(native, vehicle) : GameplayState::Passenger;
            const auto speed = native.try_call<float>(natives::ENTITY::GET_ENTITY_SPEED, vehicle);
            if (speed && *speed >= 0.0f && *speed <= leonidacord::maxSpeedTenths / 10.0f) {
                activity.speedTenths = static_cast<int>(std::lround(*speed * 10.0f));
            }
        }
    } else if (native.call<bool>(natives::PED::IS_PED_IN_PARACHUTE_FREE_FALL, ped)) {
        activity.state = GameplayState::Skydiving;
    } else if (native.call<bool>(natives::PED::IS_PED_SWIMMING_UNDER_WATER, ped)) {
        activity.state = GameplayState::Diving;
    } else if (native.call<bool>(natives::PED::IS_PED_SWIMMING, ped)) {
        activity.state = GameplayState::Swimming;
    } else if (native.call<bool>(natives::PED::IS_PED_CLIMBING, ped)) {
        activity.state = GameplayState::Climbing;
    } else if (native.call<bool>(natives::PED::IS_PED_ON_FOOT, ped)) {
        const auto speed = native.call<float>(natives::ENTITY::GET_ENTITY_SPEED, ped);
        if (native.call<bool>(natives::TASK::IS_PED_SPRINTING, ped)) {
            activity.state = GameplayState::Sprinting;
        } else if (speed >= 2.5f) {
            activity.state = GameplayState::Running;
        } else {
            activity.state = speed >= 0.3f ? GameplayState::Walking : GameplayState::OnFoot;
        }
        activity.state = findOnFootState(native, ped, activity.state);
    }
}

Character findCharacter(NativeInvoker native) {
    switch (native.call<std::uint32_t>(natives::PLAYER::_GET_PLAYER_CHARACTER_HASH, std::uint32_t{0})) {
    case 0x072B3FF4: return Character::Jason;
    case 0xD058819F: return Character::Lucia;
    default: return Character::Unknown;
    }
}

GameplayActivity sampleGameplay(const vise_host_api_v1* host, bool acceptMods) {
    const NativeInvoker native(host);
    if (native.call<bool>(natives::DLC::GET_IS_INITIAL_LOADING_SCREEN_ACTIVE) ||
        native.call<bool>(natives::DLC::GET_IS_LOADING_SCREEN_ACTIVE)) {
        return {GameplayState::Loading};
    }
    if (native.call<bool>(natives::ANIMSCENE::_IS_CUTSCENE_PLAYING)) {
        return {GameplayState::Cutscene};
    }
    if (!native.call<bool>(natives::CAMERA::IS_SCREEN_FADED_IN)) {
        return {};
    }
    const auto ped = native.call<vise::NativeHandle>(natives::PLAYER::PLAYER_PED_ID);
    if (!ped.valid() || !native.call<bool>(natives::ENTITY::DOES_ENTITY_EXIST, ped)) {
        return {};
    }
    if (native.call<bool>(natives::PED::IS_PED_DEAD_OR_DYING, ped, true)) {
        return {GameplayState::Incapacitated};
    }

    GameplayActivity activity;
    sampleMovement(native, ped, activity);
    activity.character = findCharacter(native);
    const auto stars = native.call<std::int32_t>(natives::PLAYER::GET_PLAYER_WANTED_LEVEL, ped);
    if (stars >= 1 && stars <= 6) {
        activity.wantedStars = static_cast<unsigned>(stars);
    }
    if (activity.state != GameplayState::Unknown) {
        if (const auto coords = native.try_call<vise::Vec3>(natives::ENTITY::GET_ENTITY_COORDS, ped, true)) {
            activity.region = findRegion(*coords);
            if (activity.region != Region::Unknown) {
                updateLocation(*coords, acceptMods);
                activity.place = describePlace(activity.state);
            }
        }
    }
    return activity;
}

bool publishSnapshot(const vise_host_api_v1* host, ULONGLONG now) {
    const MappedView view(mappingName, sizeof(GameplaySnapshot));
    if (!view.address) {
        return false;
    }
    auto& shared = *static_cast<GameplaySnapshot*>(view.address);
    const bool acceptMods = shared.acceptMods != 0;
    auto activity = sampleGameplay(host, acceptMods);
    if (acceptMods && activity.state != GameplayState::Unknown && activity.state != GameplayState::Loading) {
        activity.mod = modEvents.current(now);
    }
    leonidacord::writeSnapshot(shared, activity, now);
    if (acceptMods) {
        modEvents.share(activity);
    }
    return true;
}

bool publishPacked(const vise_host_api_v1* host, ULONGLONG now, const wchar_t* name, GameplayVersion version) {
    const MappedView view(name, sizeof(LONG64));
    if (!view.address) {
        return false;
    }
    const auto activity = sampleGameplay(host, false);
    InterlockedExchange64(static_cast<LONG64*>(view.address), leonidacord::packGameplay(activity, now, version));
    return true;
}

void VISE_CALL onTick(void* user, double) {
    const auto host = static_cast<const vise_host_api_v1*>(user);
    if (!announced) {
        announced = true;
        modEvents.announce();
    }
    if (sharing) {
        watchForShots(NativeInvoker(host));
    }

    const auto now = GetTickCount64();
    if (now < nextSample) {
        return;
    }
    nextSample = now + 1000;
    sharing = publishSnapshot(host, now) ||
        publishPacked(host, now, packedMappingName, GameplayVersion::Packed) ||
        publishPacked(host, now, legacyMappingName, GameplayVersion::Legacy);
}

}  // namespace

VISE_PLUGIN_ENTRY(const vise_host_api_v1* host, vise_plugin_info_v1* info) {
    const vise::Host api(host);
    if (const auto status = api.check(); status != VISE_OK) {
        return status;
    }
    if (!host->unregister_tick || !host->invoke_native || !api.has_capability("script_tick")) {
        return VISE_ERR_NOT_SUPPORTED;
    }
    if (const auto status = vise::fill_info(info, "LeonidaCord", "1.1.0", "LeonidaCord"); status != VISE_OK) {
        return status;
    }
    leonidacord::gameplayMappingName(mappingName, GetCurrentProcessId(), GameplayVersion::Current);
    leonidacord::gameplayMappingName(packedMappingName, GetCurrentProcessId(), GameplayVersion::Packed);
    leonidacord::gameplayMappingName(legacyMappingName, GetCurrentProcessId(), GameplayVersion::Legacy);
    nextSample = 0;
    lastShot = 0;
    sharing = false;
    announced = false;
    const auto status = api.register_tick(onTick, const_cast<vise_host_api_v1*>(host), &tick);
    if (status == VISE_OK) {
        modEvents.start(api);
    }
    return status;
}

VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* host) {
    modEvents.stop();
    vise::Host(host).unregister_tick(tick);
    tick = {};
}

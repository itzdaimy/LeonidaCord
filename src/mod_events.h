#pragma once

#include "areas.h"
#include "gameplay_activity.h"
#include "json.h"

#include <vise.hpp>

#include <map>
#include <optional>
#include <string>

namespace leonidacord {

class ModEvents {
public:
    explicit ModEvents(AreaMap& areas) : areas_(areas) {}

    void start(vise::Host host);
    void stop();
    void announce();
    void share(const GameplayActivity& activity);
    ModText current(ULONGLONG now);

private:
    struct Entry {
        ModText text;
        int priority;
        ULONGLONG updated;
        ULONGLONG expires;
    };

    static void VISE_CALL onPresence(void* user, vise_str_view_t name, vise_str_view_t payload);
    static void VISE_CALL onArea(void* user, vise_str_view_t name, vise_str_view_t payload);
    void updatePresence(const std::optional<Json>& request);
    void updateArea(const std::optional<Json>& request);

    AreaMap& areas_;
    vise::Host host_;
    vise_handle_t presenceHandle_{};
    vise_handle_t areaHandle_{};
    std::map<std::string, Entry, std::less<>> entries_;
    std::string shared_;
};

}

#pragma once

#include <cstdint>
#include <memory>
#include <string>
#include <string_view>

namespace leonidacord {

struct PublishResult {
    enum class State { Pending, Published, Failed };

    State state = State::Pending;
    std::string error;
    bool rejected = false;
};

class DiscordPresence {
public:
    DiscordPresence(std::uint64_t applicationId, std::string_view artwork,
                    std::uint64_t startUnixSeconds);
    ~DiscordPresence();

    DiscordPresence(const DiscordPresence&) = delete;
    DiscordPresence& operator=(const DiscordPresence&) = delete;

    std::shared_ptr<const PublishResult> publish(std::string_view details = {}, std::string_view state = {},
                                                 std::string_view smallImage = {}, std::string_view smallText = {});
    void poll();
    void clear();

private:
    bool connect();
    bool send(std::uint32_t opcode, const std::string& body);
    void sendActivity();
    void handle(std::uint32_t opcode, const std::string& body);
    void fail(std::string error, bool rejected = false);
    void disconnect();

    std::uint64_t applicationId_;
    std::string activityFields_;
    std::string artwork_;
    std::string smallImage_;
    std::string smallText_;
    std::string details_;
    std::string state_;
    void* pipe_;
    bool ready_ = false;
    std::string received_;
    std::shared_ptr<PublishResult> pending_;
    std::string nonce_;
    std::uint64_t sequence_ = 0;
};

}

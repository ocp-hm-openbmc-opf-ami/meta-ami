#include "est-config.hpp"

#include "Encryption.hpp"

#include <arpa/inet.h>
#include <dirent.h>
#include <sys/stat.h>

#include <boost/asio/io_context.hpp>
#include <boost/asio/steady_timer.hpp>
#include <sdbusplus/asio/connection.hpp>
#include <sdbusplus/asio/object_server.hpp>
#include <sdbusplus/bus/match.hpp>
#include <sdbusplus/message.hpp>

#include <cctype>
#include <chrono>
#include <cstdio>
#include <fstream>
#include <functional>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>

namespace est::config
{

namespace
{

constexpr auto defaultConfPath = "/etc/est/est-client.conf";
constexpr auto busName = "xyz.openbmc_project.EST.Config";
constexpr auto objPath = "/xyz/openbmc_project/est/config";
constexpr auto ifaceName = "xyz.openbmc_project.EST.Config";

// Strip surrounding double quotes and any trailing inline comment.
std::string unquote(std::string v)
{
    if (!v.empty() && v.front() == '"')
    {
        auto end = v.find('"', 1);
        if (end != std::string::npos)
        {
            return v.substr(1, end - 1);
        }
        return v.substr(1);
    }
    auto hash = v.find('#');
    if (hash != std::string::npos)
    {
        v = v.substr(0, hash);
    }
    auto last = v.find_last_not_of(" \t\r\n");
    if (last != std::string::npos)
    {
        v = v.substr(0, last + 1);
    }
    return v;
}

// RFC 1123 hostname: dot-separated labels of alnum/'-', 1-63 chars each,
// labels not starting or ending with '-', total length <= 253.
bool isValidHostname(const std::string& host)
{
    if (host.empty() || host.size() > 253)
    {
        return false;
    }
    size_t labelLen = 0;
    char prev = '.';
    for (char c : host)
    {
        if (c == '.')
        {
            if (labelLen == 0 || prev == '-')
            {
                return false;
            }
            labelLen = 0;
        }
        else
        {
            if (!(std::isalnum(static_cast<unsigned char>(c)) || c == '-'))
            {
                return false;
            }
            if (labelLen == 0 && c == '-')
            {
                return false;
            }
            if (++labelLen > 63)
            {
                return false;
            }
        }
        prev = c;
    }
    return labelLen != 0 && prev != '-';
}

// Absolute path of the most-recently-modified regular file in the BMC
// authority truststore dir, or "" if none. The c_rehash hash symlinks are
// skipped so only the raw uploaded CA files are considered.
std::string newestAuthorityCert()
{
    constexpr const char* authorityDir = "/etc/ssl/certs/authority";
    DIR* dir = opendir(authorityDir);
    if (!dir)
    {
        return {};
    }
    std::string newest;
    struct timespec newestTime{};
    for (dirent* ent = readdir(dir); ent != nullptr; ent = readdir(dir))
    {
        if (ent->d_name[0] == '.')
        {
            continue;
        }
        std::string full = std::string(authorityDir) + "/" + ent->d_name;
        struct stat st;
        if (lstat(full.c_str(), &st) != 0 || !S_ISREG(st.st_mode))
        {
            continue; // skip hash symlinks, subdirs, unreadable entries
        }
        if (newest.empty() || st.st_mtim.tv_sec > newestTime.tv_sec ||
            (st.st_mtim.tv_sec == newestTime.tv_sec &&
             st.st_mtim.tv_nsec > newestTime.tv_nsec))
        {
            newest = full;
            newestTime = st.st_mtim;
        }
    }
    closedir(dir);
    return newest;
}

} // namespace

void validate(const std::string& value)
{
    for (char c : value)
    {
        if (c == '"' || c == '`' || c == '$' || c == '\\' || c == '\n' ||
            c == '\r')
        {
            throw std::invalid_argument(
                "value contains a character unsafe for the config file");
        }
    }
}

void validateServer(const std::string& value)
{
    validate(value);
    if (value.empty())
    {
        throw std::invalid_argument("Server must not be empty");
    }
    struct in_addr v4;
    struct in6_addr v6;
    if (inet_pton(AF_INET, value.c_str(), &v4) == 1 ||
        inet_pton(AF_INET6, value.c_str(), &v6) == 1)
    {
        return; // IPv4 or IPv6 literal
    }
    if (!isValidHostname(value))
    {
        throw std::invalid_argument(
            "Server must be a valid hostname, IPv4, or IPv6 address");
    }
}

void validatePort(const std::string& value)
{
    if (value != "8085")
    {
        throw std::invalid_argument("Port must be 8085");
    }
}

void validateUser(const std::string& value)
{
    validate(value);
    if (value.size() > 255)
    {
        throw std::invalid_argument("User is too long");
    }
    for (char c : value)
    {
        // ':' terminates the userid in HTTP basic auth (RFC 7617).
        if (c == ':' || std::isspace(static_cast<unsigned char>(c)) ||
            std::iscntrl(static_cast<unsigned char>(c)))
        {
            throw std::invalid_argument(
                "User must not contain ':', whitespace, or control characters");
        }
    }
}

void validatePassword(const std::string& value)
{
    validate(value);
    if (value.size() > 255)
    {
        throw std::invalid_argument("Password is too long");
    }
    for (char c : value)
    {
        if (std::iscntrl(static_cast<unsigned char>(c)))
        {
            throw std::invalid_argument(
                "Password must not contain control characters");
        }
    }
}

void validateCACert(const std::string& value)
{
    validate(value);
    if (value.empty())
    {
        return; // empty clears the trust-anchor override
    }
    if (value.size() > 4096)
    {
        throw std::invalid_argument("CACert path is too long");
    }
    if (value.front() != '/')
    {
        throw std::invalid_argument("CACert must be an absolute path");
    }
    if (value.find("..") != std::string::npos)
    {
        throw std::invalid_argument("CACert must not contain '..'");
    }
    for (char c : value)
    {
        if (!(std::isalnum(static_cast<unsigned char>(c)) || c == '/' ||
              c == '.' || c == '-' || c == '_'))
        {
            throw std::invalid_argument(
                "CACert path contains invalid characters");
        }
    }
}

ConfFile::ConfFile(std::string path) : path(std::move(path)) {}

std::string ConfFile::get(const std::string& key) const
{
    std::ifstream in(path);
    if (!in)
    {
        return {};
    }
    std::string line;
    const std::string prefix = key + "=";
    while (std::getline(in, line))
    {
        auto start = line.find_first_not_of(" \t");
        if (start == std::string::npos)
        {
            continue;
        }
        if (line.compare(start, prefix.size(), prefix) == 0)
        {
            return unquote(line.substr(start + prefix.size()));
        }
    }
    return {};
}

void ConfFile::set(const std::string& key, const std::string& value)
{
    validate(value);

    std::vector<std::string> lines;
    bool found = false;
    const std::string prefix = key + "=";
    const std::string replacement = key + "=\"" + value + "\"";

    {
        std::ifstream in(path);
        std::string line;
        while (std::getline(in, line))
        {
            auto start = line.find_first_not_of(" \t");
            if (start != std::string::npos &&
                line.compare(start, prefix.size(), prefix) == 0)
            {
                lines.push_back(replacement);
                found = true;
            }
            else
            {
                lines.push_back(line);
            }
        }
    }

    if (!found)
    {
        lines.push_back(replacement);
    }

    const std::string tmp = path + ".tmp";
    {
        std::ofstream out(tmp, std::ios::trunc);
        if (!out)
        {
            throw std::runtime_error("cannot open config for writing");
        }
        for (const auto& l : lines)
        {
            out << l << '\n';
        }
    }
    // rename() does not inherit the destination's mode, so lock the temp file
    // to owner-only before it replaces the config (which holds the password).
    ::chmod(tmp.c_str(), S_IRUSR | S_IWUSR);
    if (std::rename(tmp.c_str(), path.c_str()) != 0)
    {
        std::remove(tmp.c_str());
        throw std::runtime_error("cannot replace config file");
    }
}

} // namespace est::config

int main()
{
    using namespace est::config;

    const char* env = std::getenv("EST_CONF");
    ConfFile conf(env ? env : defaultConfPath);

    boost::asio::io_context io;
    auto conn = std::make_shared<sdbusplus::asio::connection>(io);
    sdbusplus::asio::object_server server(conn);

    auto iface = server.add_interface(objPath, ifaceName);

    // Bind one string property to a config key. The setter runs the
    // property-specific validator, persists it to the file, and updates the
    // cached value. A throwing validator rejects the D-Bus set request.
    using Validator = std::function<void(const std::string&)>;
    auto addProp = [&](const char* prop, const char* key, Validator check) {
        iface->register_property(
            std::string(prop), conf.get(key),
            [&conf, key, check](const std::string& req, std::string& old) {
                check(req);
                // Idempotent: if the value is already stored, report success
                // without rewriting the file.
                if (conf.get(key) != req)
                {
                    conf.set(key, req);
                }
                old = req;
                return true;
            });
    };

    addProp("Server", "EST_SERVER", validateServer);
    addProp("Port", "EST_PORT", validatePort);
    addProp("User", "EST_USER", validateUser);
    addProp("CACert", "EST_CACERT", validateCACert);

    // Master switch for the whole agent. Persisted as EST_ENABLED="1"/"0";
    // a missing key defaults to disabled. Both TriggerEnroll below and
    // est-enroll.sh refuse to enroll/renew while this is false.
    auto isEnabled = [&conf]() {
        std::string v = conf.get("EST_ENABLED");
        return v == "1" || v == "true" || v == "yes" || v == "on";
    };
    iface->register_property(std::string("Enabled"), isEnabled(),
                             [&conf](const bool& req, bool& old) {
                                 std::string want = req ? "1" : "0";
                                 if (conf.get("EST_ENABLED") != want)
                                 {
                                     conf.set("EST_ENABLED", want);
                                 }
                                 old = req;
                                 return true;
                             });

    // The password is stored AES-256-CBC encrypted in the config file and is
    // never exposed over D-Bus: the property reads back empty, and incoming
    // values are encrypted before being persisted (write-only semantics).
    iface->register_property(
        std::string("Password"), std::string(""),
        [&conf](const std::string& req, std::string& old) {
            validatePassword(req);
            // Idempotent: skip if the same password is already stored.
            if (est::crypto::decryptString(conf.get("EST_PASSWORD")) != req)
            {
                std::string enc = est::crypto::encryptString(req);
                if (enc.empty() && !req.empty())
                {
                    throw std::runtime_error("failed to encrypt password");
                }
                conf.set("EST_PASSWORD", enc);
            }
            old = ""; // keep the exposed value empty
            return true;
        });

    // Kick off enrollment after the settings have been written. Refused with a
    // D-Bus error while EST is disabled.
    iface->register_method("TriggerEnroll", [conn, isEnabled]() {
        if (!isEnabled())
        {
            throw std::runtime_error(
                "EST is disabled; enable it before triggering enrollment");
        }
        auto m = conn->new_method_call(
            "org.freedesktop.systemd1", "/org/freedesktop/systemd1",
            "org.freedesktop.systemd1.Manager", "StartUnit");
        m.append("est-enroll.service", "replace");
        conn->call_noreply(m);
    });

    // Automatically track the CA trust anchor: whenever a certificate is
    // installed into (or removed from) the BMC authority truststore, point
    // CACert at the most-recently-added authority CA file. The certificate
    // manager already emits ObjectManager signals; we only subscribe here.
    auto refreshCACert = [&conf, iface](bool force) {
        std::string newest = newestAuthorityCert();
        if (newest.empty())
        {
            return;
        }
        try
        {
            validateCACert(newest);
        }
        catch (const std::exception&)
        {
            return;
        }
        // At startup don't clobber a CACert the admin pointed outside the
        // authority store; a live truststore change (force) always wins.
        const std::string current = conf.get("EST_CACERT");
        const bool autoManaged =
            current.empty() ||
            current.rfind("/etc/ssl/certs/authority/", 0) == 0;
        if (!force && !autoManaged)
        {
            return;
        }
        if (current != newest)
        {
            conf.set("EST_CACERT", newest);
            iface->set_property("CACert", newest);
        }
    };

    // Coalesce signal bursts and give the cert manager a moment to finish
    // writing the file before scanning for it (a few short retries).
    auto refreshTimer = std::make_shared<boost::asio::steady_timer>(io);
    auto scheduleRefresh = std::make_shared<std::function<void(int)>>();
    *scheduleRefresh = [&conf, refreshCACert, refreshTimer,
                        scheduleRefresh](int attempts) {
        refreshTimer->expires_after(std::chrono::milliseconds(500));
        refreshTimer->async_wait(
            [&conf, refreshCACert, scheduleRefresh,
             attempts](const boost::system::error_code& ec) {
                if (ec)
                {
                    return; // superseded by a newer signal (debounced)
                }
                const std::string before = conf.get("EST_CACERT");
                refreshCACert(true);
                if (conf.get("EST_CACERT") == before && attempts > 1)
                {
                    (*scheduleRefresh)(attempts - 1);
                }
            });
    };

    auto onTruststoreChange = [scheduleRefresh](sdbusplus::message_t&) {
        (*scheduleRefresh)(6);
    };

    auto caAddedMatch = std::make_shared<sdbusplus::bus::match_t>(
        *conn,
        "type='signal',interface='org.freedesktop.DBus.ObjectManager',"
        "member='InterfacesAdded',"
        "path_namespace='/xyz/openbmc_project/certs/authority/truststore'",
        onTruststoreChange);
    auto caRemovedMatch = std::make_shared<sdbusplus::bus::match_t>(
        *conn,
        "type='signal',interface='org.freedesktop.DBus.ObjectManager',"
        "member='InterfacesRemoved',"
        "path_namespace='/xyz/openbmc_project/certs/authority/truststore'",
        onTruststoreChange);

    iface->initialize();
    conn->request_name(busName);

    refreshCACert(false); // initial sync at startup

    io.run();
    return 0;
}

extern "C"
{
#include "pam_helper.h"
}

#include <arpa/inet.h>
#include <errno.h>
#include <netdb.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <Encryption.hpp>
#include <boost/asio/io_context.hpp>
#include <boost/asio/steady_timer.hpp>
#include <boost/container/flat_map.hpp>
#include <nlohmann/json.hpp>
#include <sdbusplus/asio/object_server.hpp>
#include <sdbusplus/message.hpp>
#include <stdplus/net/addr/ip.hpp>
#include <stdplus/numeric/endian.hpp>
#include <stdplus/numeric/str.hpp>
#include <stdplus/str/conv.hpp>

#include <algorithm>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <optional>
#include <regex>
#include <stdexcept>
#include <string>
#include <vector>
using json = nlohmann::json;

#define TRUE 1
#define FALSE 0
#define NUM_OF_PAM_USERS 16
#define RADIUSCLIENTCONF "/etc/radiusclient/radiusclient.conf"
#define RADIUSSERVERCONF "/etc/radiusclient/servers"
#define RADIUSJSONCONF "/var/lib/radius-configuration.json"
#define RADIUS_UPDATE_PASSWORD 0
#define RADIUS_UPDATE_IP 1

static constexpr const char* radiusService =
    "xyz.openbmc_project.Radius.Config";
static constexpr const char* radiusObj =
    "/xyz/openbmc_project/user/Radius/Config";
static constexpr const char* radiusIntf =
    "xyz.openbmc_project.User.Radius.Config";

static constexpr const char* radiusRoleObj =
    "/xyz/openbmc_project/user/Radius/role_map";
static constexpr const char* radiusRoleIntf =
    "xyz.openbmc_project.User.Radius.role_map";
constexpr const char* priv_admin = "priv-admin";
constexpr const char* priv_operator = "priv-operator";
constexpr const char* priv_user = "priv-user";
constexpr const char* priv_noaccess = "priv-noaccess";
static const std::vector<std::string> privilege_list = {
    priv_admin, priv_operator, priv_user, priv_noaccess};

std::vector<std::string> vec = {"authserver", "acctserver"};
bool readWrite = 0;

pamusr_t pamusrtbl[NUM_OF_TBLTYPES][NUM_OF_PAM_USERS] = {};

tblinfo_t tblinfo[NUM_OF_TBLTYPES] = {
    {0, LDAP_FIRST_UID, LDAP_FIRST_UID, LDAP_LAST_UID},
    {0, AD_FIRST_UID, AD_FIRST_UID, AD_LAST_UID},
    {0, RADIUS_FIRST_UID, RADIUS_FIRST_UID, RADIUS_LAST_UID}};

static constexpr const char* userService = "xyz.openbmc_project.User.Manager";
static constexpr const char* userAttriIntf =
    "xyz.openbmc_project.User.Attributes";
void updateConfFile(std::string confFile, std::vector<std::string> matchString,
                    std::string replaceString, bool readWrite)
{
    std::string confFileTmp = confFile + "tmp";
    std::ifstream file(confFile);
    std::string lineBuf;
    std::string tempBuf;
    std::string spaceBuf = {"    "};
    std::string readConf;

    if (!file.is_open())
    {
        std::cerr << "Failed to open file" << confFile << std::endl;
        return;
    }

    std::ofstream outFile(confFileTmp);
    if (!outFile.is_open())
    {
        std::cerr << "Failed to open file" << confFileTmp << std::endl;
        file.close();
        return;
    }

    size_t i = 0;
    while (std::getline(file, lineBuf))
    {
        if ((i < matchString.size()) &&
            (strstr(lineBuf.c_str(), matchString[i].c_str()) != nullptr))
        {
            if (readWrite == 1)
            {
                sscanf(lineBuf.c_str(), "%s%s", tempBuf.c_str(),
                       readConf.c_str());
                std::cerr << readConf << std::endl;
                replaceString = readConf.c_str();
                break;
            }
            /*matchString += "  " + replaceString*/
            tempBuf = matchString[i] + spaceBuf + replaceString;
            outFile << tempBuf << std::endl;
            i++;
        }
        else
        {
            outFile << lineBuf << std::endl;
        }
    }

    file.close();
    outFile.close();
    if (readWrite == 1)
    {
        if (std::remove(confFileTmp.c_str()) != 0)
        {
            std::cerr << "Error deleting file: " << confFileTmp << std::endl;
            return;
        } // remove temp file ;
    }
    else
    {
        if (std::rename(confFileTmp.c_str(), confFile.c_str()) != 0)
        {
            std::cerr << "Error renaming temporary file.\n";
            return;
        }
    }
    return;
}

void updateServerFile(const std::string& filename, int IpOrPassword,
                      const std::string& src)
{
    std::string lastLine;
    int LineNumber = 0;
    std::string currentLine;
    std::string Buffer;
    std::string EncryptedPswd;

    std::ifstream infile(filename);
    if (!infile)
    {
        std::cerr << "Error opening file!" << std::endl;
        return;
    }

    std::ofstream outfile("/etc/radiusclient/servers.txt");
    if (!outfile)
    {
        std::cerr << "Error opening file for writing!" << std::endl;
        infile.close();
        return;
    }
    while (std::getline(infile, currentLine))
    {
        LineNumber++;
        if (LineNumber == 5)
        {
            Buffer = currentLine;
            break;
        }
        else
        {
            outfile << currentLine << std::endl;
        }
    }

    if (Buffer.empty())
    {
        Buffer = "servername\tsecretcode";
    }

    char* token = strtok((char*)Buffer.c_str(), "\t");
    if (IpOrPassword == 0)
    {
        EncryptedPswd = encryptString(src);
        outfile << token << "\t" << EncryptedPswd;
    }
    else
    {
        token = strtok(NULL, "\t");
        outfile << src << "\t" << token;
    }

    infile.close();
    outfile.close();
    if (std::rename("/etc/radiusclient/servers.txt",
                    "/etc/radiusclient/servers") != 0)
    {
        std::cerr << "Error renaming temporary file.\n";
        return;
    }

    return;
}

namespace ip_util
{

enum class Type
{
    GATEWAY4_ADDRESS,
    GATEWAY6_ADDRESS,
    IP4_ADDRESS,
    IP6_ADDRESS,
    SUBNETMASK
};

inline bool in6AddrIetfProtocolAssignment(in6_addr* addr)
{
    return (ntohl(addr->__in6_u.__u6_addr32[0]) >= 0x20010000 &&
            ntohl(addr->__in6_u.__u6_addr32[0]) <= 0x200101ff);
}

inline bool in6AddrDoc(in6_addr* addr)
{
    return ntohl(addr->__in6_u.__u6_addr32[0]) == 0x20010db8;
}

static void isValidIPv6Addr(in6_addr* addr, Type type)
{
    std::string strType{"Gateway"};
    if (type == Type::IP6_ADDRESS)
    {
        strType = "IPv6";
        if (in6AddrIetfProtocolAssignment(addr))
        {
            throw std::invalid_argument(
                strType + " address is IETF Protocol Assignments.");
        }
        else if (in6AddrDoc(addr))
        {
            throw std::invalid_argument(strType + " address is Documentation.");
        }
        else if (IN6_IS_ADDR_LINKLOCAL(addr))
        {
            throw std::invalid_argument(strType + " address is Link-local.");
        }
    }

    if (IN6_IS_ADDR_LOOPBACK(addr))
    {
        throw std::invalid_argument(strType + " is Loopback.");
    }
    else if (IN6_IS_ADDR_MULTICAST(addr))
    {
        throw std::invalid_argument(strType + " is Multicast.");
    }
    else if (IN6_IS_ADDR_SITELOCAL(addr))
    {
        throw std::invalid_argument(strType + " is Sitelocal.");
    }
    else if (IN6_IS_ADDR_V4MAPPED(addr))
    {
        throw std::invalid_argument(strType + " is V4Mapped.");
    }
    else if (IN6_IS_ADDR_UNSPECIFIED(addr))
    {
        throw std::invalid_argument(strType + " is Unspecified.");
    }
}

inline bool validateIPv6address(std::string addr, Type type)
{
    try
    {
        std::optional<stdplus::InAnyAddr> Addrs;
        Addrs.emplace(stdplus::fromStr<stdplus::In6Addr>(addr));
        isValidIPv6Addr(reinterpret_cast<in6_addr*>(&Addrs.value()), type);
        return true;
    }
    catch (const std::exception& e)
    {
        std::cerr << "validateIPv6address IP : " << addr
                  << " is Invalid & Error Returned is : " << e.what()
                  << std::endl;
        return false;
    }
}

inline bool isValidIPv4Address(in_addr* addr, Type type)
{
    uint8_t ip[4];
    in_addr_t tmp = stdplus::ntoh(addr->s_addr);
    for (int i = 0; i < 4; i++)
    {
        ip[i] = (tmp >> (8 * (3 - i))) & 0xFF;
    }
    if (type == Type::GATEWAY4_ADDRESS)
    {
        if (ip[0] == 0)
        {
            // Gateway starts with 0
            return false;
        }
    }
    else if (type == Type::IP4_ADDRESS || type == Type::SUBNETMASK)
    {
        if (ip[0] == 0 && ip[1] == 0 && ip[2] == 0 && ip[3] == 0)
        {
            // IPv4 address is 0.0.0.0
            return false;
        }
    }
    return true;
}

inline bool isValidIPv4Addr(std::string addr, Type type)
{
    try
    {
        std::optional<stdplus::InAnyAddr> Addrs;
        Addrs.emplace(stdplus::fromStr<stdplus::In4Addr>(addr));
        bool ValidIPv4Addrflag = isValidIPv4Address(
            reinterpret_cast<in_addr*>((&Addrs.value())), type);
        return ValidIPv4Addrflag;
    }
    catch (const std::exception& e)
    {
        std::cerr << "isValidIPv4Addr IP : " << addr
                  << " is Invalid & Error Returned is : " << e.what()
                  << std::endl;
        return false;
    }
}

inline bool isDomainnameValid(const std::string& domainname)
{
    // Can have Multiple Sub Domains
    // Top Level Domain is mandatory and max length is 63 characters, although
    // most are around 2-3 characters. Can have only alphabetical characters.
    // For Top Level Domain, we have limited max length and min length as 6 and
    // 2 respectively. Need to have at least one Sub Domain, apart from the Top
    // Level Domain(TLD) Each Sub Domain(label) can have up to 63 characters.
    // Each Sub Domain(label) can have alphanumeric characters, cannot start or
    // end with hyphens, need to have a trailing dot after each subdomain.
    const static std::regex pattern(
        "^([a-zA-Z0-9]([a-zA-Z0-9\\-]{0,61}[a-zA-Z0-9])?\\.)+([a-zA-Z]{2,6})$");

    return std::regex_match(domainname, pattern);
}

} // namespace ip_util

// A domain name is at most 253 characters (RFC 1035), which is also far more
// than any IPv4 or IPv6 address needs. The limit keeps a very long value away
// from the domain name regex, which can overflow the stack on long input.
static constexpr size_t maxRadiusIPLength = 253;

static bool isValidRadiusIP(const std::string& value)
{
    if (value.size() > maxRadiusIPLength)
    {
        return false;
    }

    return ip_util::isValidIPv4Addr(value, ip_util::Type::IP4_ADDRESS) ||
           ip_util::validateIPv6address(value, ip_util::Type::IP6_ADDRESS) ||
           ip_util::isDomainnameValid(value);
}

bool isPortInUse(int port)
{
    if (port >= 0 && port <= 65535)
    {
        int sock = socket(AF_INET, SOCK_STREAM, 0);
        if (sock < 0)
        {
            return false;
        }

        struct sockaddr_in addr;
        addr.sin_family = AF_INET;
        addr.sin_addr.s_addr = INADDR_ANY;
        addr.sin_port = htons(port);

        int result = bind(sock, (struct sockaddr*)&addr, sizeof(addr));
        close(sock);

        if (result < 0)
        {
            return false;
        }
        else
        {
            return true;
        }
    }
    else
    {
        return false;
    }
}

void updateJsonField(const std::string& filename, const std::string& section,
                     const std::string& key, auto value)
{
    std::ifstream inFile(filename);
    json data;

    if (inFile.is_open())
    {
        try
        {
            inFile >> data;
        }
        catch (nlohmann::json::exception& e)
        {
            std::cout << "parsePefConf: Error parsing PEF config file"
                      << std::endl;
            inFile.close();
            return;
        }
        catch (std::out_of_range& e)
        {
            std::cout << "parsePefConf: Error invalid type" << std::endl;
            inFile.close();
            return;
        }
        inFile.close();
    }

    data[section][key] = value;

    std::ofstream outFile(filename);
    if (outFile.is_open())
    {
        outFile << data.dump(4);
        outFile.close();
    }
    else
    {
        std::cerr << "Failed to write updated JSON to file." << std::endl;
    }
}

int CreateDefaultJson(std::string filename)
{
    std::ofstream file(filename);
    if (!file.is_open())
    {
        std::cerr << "Failed to create JSON file." << std::endl;
        return 1;
    }

    json data = {{"RadiusConfig",
                  {{"Enable", false},
                   {"EnableEapTLS", false},
                   {"IP", ""},
                   {"Password", ""},
                   {"PortNumber", 0}}},
                 {"role_map",
                  {{"GroupName1", ""},
                   {"GroupName2", ""},
                   {"GroupName3", ""},
                   {"Privilege1", ""},
                   {"Privilege2", ""},
                   {"Privilege3", ""}}}};

    file << data.dump(4);
    file.close();
    return 0;
}

int main()
{
    pid_t pid = fork();
    if (pid == 0)
    {
        boost::asio::io_context io;
        auto conn = std::make_shared<sdbusplus::asio::connection>(io);
        conn->request_name(radiusService);
        auto server = sdbusplus::asio::object_server(conn);
        int retval = 0;

        std::shared_ptr<sdbusplus::asio::dbus_interface> radIface =
            server.add_interface(radiusObj, radiusIntf);

        std::shared_ptr<sdbusplus::asio::dbus_interface> radRoleIface =
            server.add_interface(radiusRoleObj, radiusRoleIntf);
        std::string oldstring;
        std::string newstring;

        std::ifstream file(RADIUSJSONCONF);
        if (!file.is_open())
        {
            if (CreateDefaultJson(RADIUSJSONCONF))
            {
                std::cerr << "Failed to create Radius JSON file." << std::endl;
                return 1;
            }
            file.open(RADIUSJSONCONF);
            if (!file.is_open())
            {
                std::cerr << "Failed to open newly created JSON file."
                          << std::endl;
                return 1;
            }
        }

        json data;
        try
        {
            file >> data;
            file.close();
        }
        catch (const std::exception& e)
        {
            std::cerr << "JSON parsing error: " << e.what() << std::endl;
            return 1;
        }

        // Extract RadiusConfig
        std::string ip = data["RadiusConfig"].value("IP", "");
        int portnum = data["RadiusConfig"].value("PortNumber", 0);
        std::string password = data["RadiusConfig"].value("Password", "");
        bool enable = data["RadiusConfig"].value("Enable", false);
        bool eaptlsenable = data["RadiusConfig"].value("EnableEapTLS", false);

        // Extract role_map
        std::string group1 = data["role_map"].value("GroupName1", "");
        std::string group2 = data["role_map"].value("GroupName2", "");
        std::string group3 = data["role_map"].value("GroupName3", "");
        std::string priv1 = data["role_map"].value("Privilege1", "");
        std::string priv2 = data["role_map"].value("Privilege2", "");
        std::string priv3 = data["role_map"].value("Privilege3", "");

        radRoleIface->register_property(
            "GroupName1", group1,
            [&group1, &oldstring,
             &newstring](const std::string& requested, std::string& resp) {
                updateJsonField(RADIUSJSONCONF, "role_map", "GroupName1",
                                requested);
                resp = requested;
                return 1;
            });
        radRoleIface->register_property(
            "Privilege1", priv1,
            [&priv1, &oldstring,
             &newstring](const std::string& requested, std::string& resp) {
                if (std::find(privilege_list.begin(), privilege_list.end(),
                              requested) != privilege_list.end())
                {
                    updateJsonField(RADIUSJSONCONF, "role_map", "Privilege1",
                                    requested);
                    resp = requested;
                    return 1;
                }
                else
                {
                    return 0;
                }
            });

        radRoleIface->register_property(
            "GroupName2", group2,
            [&group2, &oldstring,
             &newstring](const std::string& requested, std::string& resp) {
                updateJsonField(RADIUSJSONCONF, "role_map", "GroupName2",
                                requested);
                resp = requested;
                return 1;
            });
        radRoleIface->register_property(
            "Privilege2", priv2,
            [&priv2, &oldstring,
             &newstring](const std::string& requested, std::string& resp) {
                if (std::find(privilege_list.begin(), privilege_list.end(),
                              requested) != privilege_list.end())
                {
                    updateJsonField(RADIUSJSONCONF, "role_map", "Privilege2",
                                    requested);
                    resp = requested;
                    return 1;
                }
                else
                {
                    return 0;
                }
            });
        radRoleIface->register_property(
            "GroupName3", group3,
            [&group3, &oldstring,
             &newstring](const std::string& requested, std::string& resp) {
                updateJsonField(RADIUSJSONCONF, "role_map", "GroupName3",
                                requested);
                resp = requested;
                return 1;
            });
        radRoleIface->register_property(
            "Privilege3", priv3,
            [&priv3, &oldstring,
             &newstring](const std::string& requested, std::string& resp) {
                if (std::find(privilege_list.begin(), privilege_list.end(),
                              requested) != privilege_list.end())
                {
                    updateJsonField(RADIUSJSONCONF, "role_map", "Privilege3",
                                    requested);
                    resp = requested;
                    return 1;
                }
                else
                {
                    return 0;
                }
            });

        radIface->register_property(
            "IP", ip,
            [&ip, &oldstring,
             &newstring](const std::string& requested, std::string& resp) {
                if (!isValidRadiusIP(requested))
                {
                    return 0;
                }
                newstring = requested;
                updateServerFile(RADIUSSERVERCONF, RADIUS_UPDATE_IP, newstring);
                updateJsonField(RADIUSJSONCONF, "RadiusConfig", "IP",
                                requested);
                addrinfo hints{}, *res = nullptr;
                hints.ai_family = AF_UNSPEC;
                if (getaddrinfo(newstring.c_str(), nullptr, &hints, &res) == 0)
                {
                    if (res->ai_family == AF_INET6)
                        newstring = "[" + newstring + "]";
                    freeaddrinfo(res);
                }
                updateConfFile(RADIUSCLIENTCONF, vec, newstring, 0);
                resp = requested;
                return 1;
            });
        radIface->register_property(
            "Password", password,
            [&password, &oldstring,
             &newstring](const std::string& requested, std::string& resp) {
                newstring = requested;
                updateServerFile(RADIUSSERVERCONF, RADIUS_UPDATE_PASSWORD,
                                 newstring);
                return 1;
            });
        radIface->register_property(
            "Enable", enable, [](const bool& requested, bool& resp) {
                updateJsonField(RADIUSJSONCONF, "RadiusConfig", "Enable",
                                requested);
                resp = requested;
                return 1;
            });

        radIface->register_property(
            "PortNumber", portnum, [](const int& requested, int& resp) {
                if (isPortInUse(requested) == true)
                {
                    updateJsonField(RADIUSJSONCONF, "RadiusConfig",
                                    "PortNumber", requested);
                    resp = requested;
                    return 1;
                }
                else
                {
                    resp = -1;
                    return 0;
                }
            });
        radIface->register_property(
            "EnableEapTLS", eaptlsenable,
            [](const bool& requested, bool& resp) {
                updateJsonField(RADIUSJSONCONF, "RadiusConfig", "EnableEapTLS",
                                requested);
                resp = requested;
                return 1;
            });

        radIface->register_method("Send",
                                  [&](const std::string& subject,
                                      const std::string& msg) { return 0; });

        radIface->initialize();
        radRoleIface->initialize();

        io.run();
    }
    else
    {
        pamusrpkt_t req, res;
        int i = 0, j = 0;
        int handle = 0, ret = 0;

        PAMH_CREATE_Q(PAM_HELPER_Q);
        PAMH_OPEN_Q(PAM_HELPER_Q, handle);
        if (handle < 0)
        {
            printf("--------- %s : error openig queue %s \n", __FILE__,
                   PAM_HELPER_Q);
            return -1;
        }
        while (1)
        {
            memset(&req, 0, sizeof(pamusrpkt_t));
            if (0 != get_pam_userinfo(&req, PAM_HELPER_Q, handle,
                                      WAIT_INFINITE_TIME))
            {
                printf(" %s : error fetching messages from queue %s \n",
                       __FILE__, PAM_HELPER_Q);
                continue;
            }
            unsigned int CheckSum = calculate_checksum(&req);
            if (CheckSum != req.checksum)
            {
                continue;
            }
            memset(&res, 0, sizeof(pamusrpkt_t));
            res.action = PAM_RESPONSE;

            if (req.pt >= NUM_OF_TBLTYPES)
            {
                res.ret = INVALID_TBL_TYPE;
                post_pam_userinfo(&res, req.srcq);
                continue;
            }

            res.pt = req.pt;

            switch (req.action)
            {
                case ADD_PAM_USER:
                {
                    int i, j, user_found = 0, index = 0;
                    pamusr_t *pusr_head, *pusr_next = &pamusrtbl[req.pt][0];
                    index = (tblinfo[req.pt].index == 0)
                                ? (NUM_OF_PAM_USERS - 1)
                                : (tblinfo[req.pt].index - 1);
                    for (i = 0, j = index; i < NUM_OF_PAM_USERS; i++)
                    {
                        pusr_head = (pusr_next + j);
                        if (strncmp(pusr_head->name, req.usr.name,
                                    strlen(pusr_head->name) + 1) == 0)
                        {
                            printf("%s :User already present in the queue\n",
                                   __FILE__);
                            if (pusr_head->priv != req.usr.priv)
                            {
                                pusr_head->priv = req.usr.priv;
                            }
                            memcpy((char*)&res.usr, (char*)&pusr_head,
                                   sizeof(pamusr_t));
                            user_found = 1;
                            break;
                        }
                        j = (j == NUM_OF_PAM_USERS - 1) ? 0 : j + 1;
                    }
                    if (user_found == 0)
                    {
                        pamusr_t* u = &pamusrtbl[req.pt][tblinfo[req.pt].index];
                        printf("Add Index: %d\n", tblinfo[req.pt].index);
                        ret = snprintf(u->name, sizeof(u->name), "%s",
                                       req.usr.name);
                        if (ret < 0 || ret >= (signed)sizeof(u->name))
                        {
                            printf("Buffer Overflow\n");
                            return -1;
                        }
                        u->priv = req.usr.priv;
                        u->uid = tblinfo[req.pt].uid++;
                        memcpy((char*)&res.usr, (char*)u, sizeof(pamusr_t));
                        tblinfo[req.pt].index++;

                        if ((tblinfo[req.pt].uid - 1) ==
                            tblinfo[req.pt].last_uid)
                        {
                            tblinfo[req.pt].uid = tblinfo[req.pt].first_uid;
                        }
                        if (tblinfo[req.pt].index == NUM_OF_PAM_USERS)
                        {
                            tblinfo[req.pt].index = 0;
                        }
                    }
                    res.ret = PAM_USER_ADDED_SUCCESSFULLY;
                    res.checksum = 0;
                    res.checksum = calculate_checksum(&res);
                    post_pam_userinfo(&res, req.srcq);
                    /* This function is used to call whenever user added in any
                     * table.*
                     * * when adding user, check whether any other database has
                     * the same name..
                     * * if then delete that user...*/
                    remove_pam_user(req.usr.name, req.pt);
                }
                break;
                case GET_USERINFO_BY_NAME:
                {
                    int indexloop = 0;
                    pamusr_t *u, *ut = &pamusrtbl[req.pt][0];

                    res.ret = PAM_USER_NOT_FOUND;

                    indexloop = (tblinfo[req.pt].index == 0)
                                    ? (NUM_OF_PAM_USERS - 1)
                                    : (tblinfo[req.pt].index - 1);

                    for (i = 0, j = indexloop; i < NUM_OF_PAM_USERS; i++)
                    {
                        u = (ut + j);
                        if (strncmp(u->name, req.usr.name,
                                    strlen(u->name) + 1) == 0)
                        {
                            memcpy((char*)&res.usr, (char*)u, sizeof(pamusr_t));
                            res.ret = PAM_USER_RETRIEVED_SUCCESSFULLY;
                            break;
                        }
                        j = (j == (NUM_OF_PAM_USERS - 1)) ? 0 : (j + 1);
                    }
                    res.checksum = 0;
                    res.checksum = calculate_checksum(&res);
                    post_pam_userinfo(&res, req.srcq);
                }
                break;
                case GET_USERINFO_BY_UID:
                {
                    int indexloop = 0;
                    pamusr_t *u, *ut = &pamusrtbl[req.pt][0];

                    res.ret = PAM_USER_NOT_FOUND;

                    indexloop = (tblinfo[req.pt].index == 0)
                                    ? (NUM_OF_PAM_USERS - 1)
                                    : (tblinfo[req.pt].index - 1);

                    for (i = 0, j = indexloop; i < NUM_OF_PAM_USERS; i++)
                    {
                        u = (ut + j);
                        if (u->uid == req.usr.uid)
                        {
                            memcpy((char*)&res.usr, (char*)u, sizeof(pamusr_t));
                            res.ret = PAM_USER_RETRIEVED_SUCCESSFULLY;
                            break;
                        }
                        j = (j == (NUM_OF_PAM_USERS - 1)) ? 0 : (j + 1);
                    }
                    res.checksum = 0;
                    res.checksum = calculate_checksum(&res);
                    post_pam_userinfo(&res, req.srcq);
                }
                break;
                case DEL_PAM_USER:
                {
                    int indexloop = 0;
                    pamusr_t *u, *ut = &pamusrtbl[req.pt][0];

                    res.ret = PAM_USER_NOT_FOUND;

                    indexloop = (tblinfo[req.pt].index == 0)
                                    ? (NUM_OF_PAM_USERS - 1)
                                    : (tblinfo[req.pt].index - 1);

                    for (i = 0, j = indexloop; i < NUM_OF_PAM_USERS; i++)
                    {
                        u = (ut + j);
                        if (strncmp(u->name, req.usr.name,
                                    strlen(u->name) + 1) == 0)
                        {
                            memset((char*)u, 0, sizeof(pamusr_t));
                            res.ret = PAM_USER_DELETED_SUCCESSFULLY;
                        }
                        j = (j == (NUM_OF_PAM_USERS - 1)) ? 0 : (j + 1);
                    }
                    post_pam_userinfo(&res, req.srcq);
                }
                break;
                default:
                {
                    res.ret = INVALID_ACTION_REQUEST;
                    post_pam_userinfo(&res, req.srcq);
                }
                break;
            }
        }
    }
    return 0;
}

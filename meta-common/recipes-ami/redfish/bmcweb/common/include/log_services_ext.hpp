#pragma once
#include "syslog.h"

#include "redfish-core/lib/log_service_header.hpp"
#include "redfish-core/lib/log_services.hpp"
#include "redfish-core/lib/redfish_util.hpp"
#include "redfish-core/lib/storage.hpp"
#include "registries/privilege_registry.hpp"
#include "system_utils.hpp"

namespace redfish
{

const std::string raidObjectPath = "/xyz/openbmc_project/logging/raid";

inline void requestRoutesRaidLog(App& app)
{
    BMCWEB_ROUTE(app, "/redfish/v1/Systems/<str>/LogServices/Raid/")
        .privileges(redfish::privileges::getLogService)
        .methods(boost::beast::http::verb::get)(
            [&app](const crow::Request& req,
                   const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
                   const std::string& systemName) {
                if (!redfish::setUpRedfishRoute(app, req, asyncResp))
                {
                    return;
                }
                if (!system_utils::validateSystemName(asyncResp, systemName))
                {
                    return;
                }
                eventlog_utils::handleSystemsAndManagersEventLogServiceGet(
                    asyncResp,
                    eventlog_utils::LogServiceParentCollection::Systems, "Raid",
                    150);
            });

    BMCWEB_ROUTE(app, "/redfish/v1/Systems/<str>/LogServices/Raid/Entries/")
        .privileges(redfish::privileges::getLogEntryCollection)
        .methods(boost::beast::http::verb::get)(
            [&app](const crow::Request& req,
                   const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
                   const std::string& systemName) {
                if (!redfish::setUpRedfishRoute(app, req, asyncResp))
                {
                    return;
                }
                if (!system_utils::validateSystemName(asyncResp, systemName))
                {
                    return;
                }
                eventlog_utils::dBusEventLogEntryCollection(
                    asyncResp,
                    eventlog_utils::LogServiceParentCollection::Systems, "Raid",
                    raidObjectPath);
            });

    BMCWEB_ROUTE(app, "/redfish/v1/Systems/<str>/LogServices/Raid/Entries/")
        .privileges(redfish::privileges::postLogEntryCollection)
        .methods(boost::beast::http::verb::post)(
            [&app](const crow::Request& req,
                   const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
                   const std::string& systemName) {
                if (!redfish::setUpRedfishRoute(app, req, asyncResp))
                {
                    return;
                }
                if (!system_utils::validateSystemName(asyncResp, systemName))
                {
                    return;
                }
                eventlog_utils::dBusEventLogEntryCreate(req, asyncResp, "Raid",
                                                        raidObjectPath);
            });

    BMCWEB_ROUTE(app,
                 "/redfish/v1/Systems/<str>/LogServices/Raid/Entries/<str>/")
        .privileges(redfish::privileges::getLogEntry)
        .methods(boost::beast::http::verb::get)(
            [&app](const crow::Request& req,
                   const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
                   const std::string& systemName, const std::string& entryId) {
                if (!redfish::setUpRedfishRoute(app, req, asyncResp))
                {
                    return;
                }
                if (!system_utils::validateSystemName(asyncResp, systemName))
                {
                    return;
                }
                eventlog_utils::dBusEventLogEntryGet(
                    asyncResp,
                    eventlog_utils::LogServiceParentCollection::Systems,
                    entryId, "Raid", raidObjectPath);
            });

    BMCWEB_ROUTE(app,
                 "/redfish/v1/Systems/<str>/LogServices/Raid/Entries/<str>/")
        .privileges(redfish::privileges::patchLogEntry)
        .methods(boost::beast::http::verb::patch)(
            [&app](const crow::Request& req,
                   const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
                   const std::string& systemName, const std::string& entryId) {
                if (!redfish::setUpRedfishRoute(app, req, asyncResp))
                {
                    return;
                }
                if (!system_utils::validateSystemName(asyncResp, systemName))
                {
                    return;
                }
                eventlog_utils::dBusEventLogEntryPatch(req, asyncResp, entryId,
                                                       raidObjectPath);
            });

    BMCWEB_ROUTE(app,
                 "/redfish/v1/Systems/<str>/LogServices/Raid/Entries/<str>/")
        .privileges(redfish::privileges::deleteLogEntry)
        .methods(boost::beast::http::verb::delete_)(
            [&app](const crow::Request& req,
                   const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
                   const std::string& systemName, const std::string& param) {
                if (!redfish::setUpRedfishRoute(app, req, asyncResp))
                {
                    return;
                }
                if (!system_utils::validateSystemName(asyncResp, systemName))
                {
                    return;
                }
                dBusEntryDelete(asyncResp, "raid", param, raidObjectPath);
            });

    BMCWEB_ROUTE(
        app,
        "/redfish/v1/Systems/<str>/LogServices/Raid/Entries/<str>/attachment/")
        .privileges(redfish::privileges::getLogEntry)
        .methods(boost::beast::http::verb::get)(
            [&app](const crow::Request& req,
                   const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
                   const std::string& systemName, const std::string& entryID) {
                if (!redfish::setUpRedfishRoute(app, req, asyncResp))
                {
                    return;
                }
                if (!system_utils::validateSystemName(asyncResp, systemName))
                {
                    return;
                }
                std::string_view accept = req.getHeaderValue("Accept");
                if (accept.find("text/html, */*") == std::string::npos &&
                    accept.find("text/html, */*;q=0.8") == std::string::npos &&
                    accept.find("*/*") == std::string::npos &&
                    accept.find("application/json") == std::string::npos)
                {
                    asyncResp->res.result(
                        boost::beast::http::status::bad_request);
                    return;
                }
                eventlog_utils::downloadEventLogEntry(asyncResp, entryID,
                                                      "Raid", raidObjectPath);
            });

    /**
     * Function handles POST method request.
     * The Clear Log actions does not require any parameter.The action deletes
     * all raid entries found in the Entries collection for this Log Service.
     */
    BMCWEB_ROUTE(
        app,
        "/redfish/v1/Systems/<str>/LogServices/Raid/Actions/LogService.ClearLog/")
        .privileges(redfish::privileges::postLogService)
        .methods(boost::beast::http::verb::post)(
            [&app](const crow::Request& req,
                   const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
                   const std::string& systemName) {
                if (!redfish::setUpRedfishRoute(app, req, asyncResp))
                {
                    return;
                }
                if constexpr (BMCWEB_EXPERIMENTAL_REDFISH_MULTI_COMPUTER_SYSTEM)
                {
                    messages::resourceNotFound(asyncResp->res, "ComputerSystem",
                                               systemName);
                    return;
                }
                if (!system_utils::validateSystemName(asyncResp, systemName))
                {
                    return;
                }
                dBusEntryDelete(asyncResp, "raid", "0", raidObjectPath);
            });
}

} // namespace redfish

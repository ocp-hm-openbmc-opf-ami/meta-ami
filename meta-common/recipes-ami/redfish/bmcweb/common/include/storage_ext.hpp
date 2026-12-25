#pragma once
#include "syslog.h"

#include "redfish-core/lib/redfish_util.hpp"
#include "redfish-core/lib/storage.hpp"
#include "registries/privilege_registry.hpp"
#ifdef ONETREE_RTP
#include "ext/lib/rep/storage.hpp" //Added this header file to call the BiosStorageInstance from the existing route using REP macro
#endif

#if (defined(ONETREE_NVME)) || defined(ONETREE_NVMEBASIC) ||                   \
    (defined(ONETREE_MSCCRAID)) || (defined(ONETREE_BRCMRAID)) ||              \
    (defined(ONETREE_BRCMRAID8)) || (defined(ONETREE_RTP))
#include "ext/include/collection_ext.hpp"
#endif
#include "include/system_utils.hpp"

namespace redfish::ext::core::resource
{

inline void handleSystemsStorageCollectionGet(
    App& app, const crow::Request& req,
    const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
    const std::string& systemName)
{
    if (!redfish::setUpRedfishRoute(app, req, asyncResp))
    {
        return;
    }
    if (!system_utils::validateSystemName(asyncResp, systemName))
    {
        return;
    }

    asyncResp->res.jsonValue["@odata.type"] =
        "#StorageCollection.StorageCollection";
    asyncResp->res.jsonValue["@odata.id"] =
        std::format("/redfish/v1/Systems/{}/Storage", systemName);
    asyncResp->res.jsonValue["Name"] = "Storage Collection";
    asyncResp->res.jsonValue["Description"] =
        "Collection of storage for this system";

    constexpr std::array<std::string_view, 1> interface{
        "xyz.openbmc_project.Inventory.Item.Storage"};
    collection::getCollectionMembers(
        asyncResp,
        boost::urls::format("/redfish/v1/Systems/{}/Storage", systemName),
        interface, "/xyz/openbmc_project/inventory", systemName,
        true); // added "true" paramater for ami storage devices);
}

inline void requestStorageCollectionRoutes(App& app)
{
    BMCWEB_ROUTE(app, "/redfish/v1/Systems/<str>/Storage/")
        .privileges(redfish::privileges::getStorageCollection)
        .methods(boost::beast::http::verb::get)(
            std::bind_front(handleSystemsStorageCollectionGet, std::ref(app)));
}

inline void afterSystemsStorageGetSubtree(
    const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
    const std::string& systemName, const std::string& storageId,
    const boost::system::error_code& ec,
    const dbus::utility::MapperGetSubTreeResponse& subtree)
{
    if (ec)
    {
        BMCWEB_LOG_DEBUG("requestRoutesStorage DBUS response error");
        messages::resourceNotFound(asyncResp->res, "#Storage.v1_13_0.Storage",
                                   storageId);
        return;
    }
    auto storage = std::ranges::find_if(
        subtree,
        [&storageId](const std::pair<std::string,
                                     dbus::utility::MapperServiceMap>& object) {
            return sdbusplus::message::object_path(object.first).filename() ==
                   storageId;
        });
    if (storage == subtree.end())
    {
#ifdef ONETREE_BRCMRAID
        {
            std::size_t raid = storageId.find("Raid_");
            std::size_t hba = storageId.find("HBA_");
            if ((raid != std::string::npos) || (hba != std::string::npos))
            {
                return;
            }
        }
#endif
#ifdef ONETREE_BRCMRAID8
        {
            std::size_t sl8 = storageId.find("Raidsl8_");
            if (sl8 != std::string::npos)
            {
                return;
            }
        }
#endif
#ifdef ONETREE_MSCCRAID
        {
            std::size_t mscc = storageId.find("mscc_");
            if ((mscc != std::string::npos))
            {
                return;
            }
        }
#endif
#if defined(ONETREE_NVME) || defined(ONETREE_NVMEBASIC)
        {
            if ((storageId == "Nvme"))
            {
                return;
            }
        }
#endif
        messages::resourceNotFound(asyncResp->res, "#Storage.v1_13_0.Storage",
                                   storageId);
        return;
    }
    asyncResp->res.jsonValue["@odata.type"] = "#Storage.v1_13_0.Storage";
    asyncResp->res.jsonValue["@odata.id"] = boost::urls::format(
        "/redfish/v1/Systems/{}/Storage/{}", systemName, storageId);
    asyncResp->res.jsonValue["Name"] = "Storage";
    asyncResp->res.jsonValue["Id"] = storageId;
    asyncResp->res.jsonValue["Status"]["State"] = "Enabled";

    redfish::getDrives(asyncResp, storageId);
    asyncResp->res.jsonValue["Controllers"]["@odata.id"] = boost::urls::format(
        "/redfish/v1/Systems/{}/Storage/{}/Controllers", systemName, storageId);
}

inline void handleSystemsStorageGet(
    App& app, const crow::Request& req,
    const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
    const std::string& systemName, const std::string& storageId)
{
    asyncResp->res.clearHeader(boost::beast::http::field::allow);
    asyncResp->res.jsonValue["Description"] = "Storage " + storageId;
    if (!redfish::setUpRedfishRoute(app, req, asyncResp))
    {
        return;
    }
    if (!system_utils::validateSystemName(asyncResp, systemName))
    {
        return;
    }
    if (!membersResponseGet(asyncResp, storageId, "StorageCollection"))
    {
        return;
    }
    asyncResp->res.addHeader("Allow", "GET");
#ifdef ONETREE_BRCMRAID
    {
        std::size_t raid = storageId.find("Raid_");
        std::size_t hba = storageId.find("HBA_");

        if ((raid != std::string::npos) || (hba != std::string::npos))
        {
            redfish::getBRCMStorageInstance(asyncResp, systemName, storageId);
        }
    }
#endif
#ifdef ONETREE_BRCMRAID8
    {
        std::size_t sl8 = storageId.find("Raidsl8_");
        if (sl8 != std::string::npos)
        {
            redfish::getSl8StorageInstance(asyncResp, systemName, storageId);
        }
    }
#endif
#ifdef ONETREE_MSCCRAID
    {
        std::size_t mscc = storageId.find("mscc_");
        if ((mscc != std::string::npos))
        {
            constexpr std::array<std::string_view, 1> interfaces = {
                "com.ami.storage.mscc.ctrl.Controller"};
            dbus::utility::getSubTree(
                "/com/ami/storage/mscc", 0, interfaces,
                std::bind_front(redfish::getMSCCStorageInstance, asyncResp,
                                systemName, storageId));
        }
    }
#endif
#if defined(ONETREE_NVME) || defined(ONETREE_NVMEBASIC)
    {
        if (storageId == "Nvme")
        {
            redfish::getStorageNvmeInstance(asyncResp);
        }
    }
#endif
#ifdef ONETREE_RTP
    {
        if (storageId.find("StorageUnit_") != std::string::npos)
        {
            handleStorageRep(asyncResp, systemName,
                                                    storageId);
            return;
        }
        if (storageId.find("RDE") != std::string::npos)
        {
            OperationRDEInstance(asyncResp, req);
            return;
        }
    }
#endif
    constexpr std::array<std::string_view, 1> interfaces = {
        "xyz.openbmc_project.Inventory.Item.Storage"};
    dbus::utility::getSubTree(
        "/xyz/openbmc_project/inventory", 0, interfaces,
        std::bind_front(afterSystemsStorageGetSubtree, asyncResp, systemName,
                        storageId));
}

inline void handleSystemsStoragePatch(
    App& app, const crow::Request& req,
    const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
    const std::string& systemName,
    [[maybe_unused]] const std::string& storageId)
{
    asyncResp->res.clearHeader(boost::beast::http::field::allow);
    if (!redfish::setUpRedfishRoute(app, req, asyncResp))
    {
        return;
    }
    if (!system_utils::validateSystemName(asyncResp, systemName))
    {
        return;
    }
#ifdef ONETREE_RTP
    if (storageId.find("RDE") != std::string::npos)
    {
        asyncResp->res.addHeader("Allow", "GET, PATCH");
        OperationRDEInstance(asyncResp, req);
        return;
    }
#endif

    asyncResp->res.addHeader("Allow", "GET");
    messages::operationNotAllowed(asyncResp->res);
    return;
}
inline void requestRoutesStorage(App& app)
{
    BMCWEB_ROUTE(app, "/redfish/v1/Systems/<str>/Storage/<str>/")
        .privileges(redfish::privileges::getStorage)
        .methods(boost::beast::http::verb::get)(
            std::bind_front(handleSystemsStorageGet, std::ref(app)));

    BMCWEB_ROUTE(app, "/redfish/v1/Systems/<str>/Storage/<str>/")
        .privileges(redfish::privileges::patchStorage)
        .methods(boost::beast::http::verb::patch)(
            std::bind_front(handleSystemsStoragePatch, std::ref(app)));

    BMCWEB_ROUTE(app, "/redfish/v1/Systems/<str>/Storage/<str>/")
        .methods(boost::beast::http::verb::post, boost::beast::http::verb::put,
                 boost::beast::http::verb::delete_)(
            [&app](const crow::Request& /* req */,
                   const std::shared_ptr<bmcweb::AsyncResp>& asyncResp,
                   const std::string& /* systemName */,
                   const std::string& storageId) {
                asyncResp->res.clearHeader(boost::beast::http::field::allow);
                if (!membersResponseGet(asyncResp, storageId,
                                        "StorageCollection"))
                {
                    return;
                }
                asyncResp->res.addHeader("Allow", "GET");
                messages::operationNotAllowed(asyncResp->res);
            });
}

} // namespace redfish::ext::core::resource

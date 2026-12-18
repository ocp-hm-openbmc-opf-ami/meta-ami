#include <map>
#include <string>
#include <unordered_set>

namespace
{
static std::map<std::string, std::unordered_set<std::string>>
    uuidPrioritySensorNameSpaces = {
        // Add per-UUID priority namespace overrides here.
        // Example:
        // {"<uuid>", {"/xyz/openbmc_project/sensors/temperature/"}},
        {"50b5c8aa-112c-ed11-8000-b83fd22dd85a",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"88583dd9-1061-ef11-8000-c470bd7416a4",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"4cead29e-fb60-ef11-8000-c470bd7442f4",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"5af04860-05df-11e4-af79-507c6f57007c",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"5af04860-05df-11e4-af79-fcd78b9196b4",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"ae0a96c0-cb06-11e5-a837-b8599f426e4a",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"ae0a96c0-cb06-11e5-a837-b8599f426ece",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"5af04860-05df-11e4-af79-507c6f4574f8",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"e4fc4c3e-70f7-e811-8000-98039b8c55b4",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"9d4ebb85-4542-5a5f-8389-960e47888eba",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"7d0fad9a-234c-56c0-8e46-f62081a84f00",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"e01ac16e-75c5-5a90-8bf8-8dd57cc4d887",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"c54d7b7b-1242-5332-87ac-f939ea3fedc5",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
        {"9954cb95-8784-5000-9b63-76045bc3f125",
         {"/xyz/openbmc_project/sensors/current/",
          "/xyz/openbmc_project/sensors/energy/",
          "/xyz/openbmc_project/sensors/power/",
          "/xyz/openbmc_project/sensors/temperature/"}},
};
} // namespace

extern "C"
{
/** @brief Get table reference for OEM sensor priority state.
 *
 *  @param[out] uuidPrioritySensorNameSpacesOut - Output UUID map copy.
 *  @return 0 on success
 */
int oemGetSensorPriority(std::map<std::string, std::unordered_set<std::string>>&
                             uuidPrioritySensorNameSpacesOut)
{
    uuidPrioritySensorNameSpacesOut = uuidPrioritySensorNameSpaces;
    return 0;
}
}

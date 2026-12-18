#include <phosphor-logging/lg2.hpp>

#include <cstdint>
#include <map>
#include <string>

namespace pldm
{
/** @brief Map of PLDM sensor IDs to customized sensor name suffixes. */
using SensorIdNameMap = std::map<uint16_t, std::string>;

/** @struct SensorNaming
 *  @brief Customized naming information for sensors from one PLDM terminus.
 *
 *  deviceName is used for every sensor belonging to the terminus. If sensors
 *  contains the requested sensor ID, its value is appended to deviceName.
 *
 *  @warning This structure is part of the dynamically loaded OEM hook ABI and
 *           must match the definition used by OT-PLDM.
 */
struct SensorNaming
{
    /** @brief Customized device name selected by terminus UUID. */
    std::string deviceName;

    /** @brief Optional sensor-specific suffixes selected by sensor ID. */
    SensorIdNameMap sensors;
};

/** @brief Map of PLDM terminus UUIDs to customized sensor naming data. */
using SensorNameTable = std::map<std::string, SensorNaming>;
} // namespace pldm

/** @brief OEM sensor naming table.
 *
 *  Each entry has the following structure:
 *  @code
 *  {uuid, {deviceName, {{sensorId, sensorNameSuffix}, ...}}}
 *  @endcode
 */
const pldm::SensorNameTable customSensorNameTable = {
    {"88583dd9-1061-ef11-8000-c470bd7416a4", {"CX755106A", {}}},
    {"5af04860-05df-11e4-af79-507c6f57007c", {"E810XXVDA2", {}}},
    {"5af04860-05df-11e4-af79-fcd78b9196b4", {"E810XXVDA2", {}}},
    {"ae0a96c0-cb06-11e5-a837-b8599f426e4a", {"MCX4121A", {}}},
    {"ae0a96c0-cb06-11e5-a837-b8599f426ece", {"MCX4121A", {}}},
    {"5af04860-05df-11e4-af79-507c6f4574f8", {"E810XXVDA4", {}}},
    {"e4fc4c3e-70f7-e811-8000-98039b8c55b4", {"MCX512F", {}}},
    {"9d4ebb85-4542-5a5f-8389-960e47888eba", {"9600_16i", {}}},
    {"7d0fad9a-234c-56c0-8e46-f62081a84f00", {"9660_16i", {}}},
    {"e01ac16e-75c5-5a90-8bf8-8dd57cc4d887", {"AC113013005R9660_16i", {}}},
    {"c54d7b7b-1242-5332-87ac-f939ea3fedc5", {"AC1140112149670_24i", {}}},
    {"9954cb95-8784-5000-9b63-76045bc3f125", {"AC11209660_16i", {}}},
    {"50b5c8aa-112c-ed11-8000-b83fd22dd85a",
     {"CX75510AA",
      {
          {1, "Temp1"},
          {3, "State3"},
          {4, "LinkState4"},
          {12, "State12"},
          {16, "LinkSpeed16"},
          {20, "State20"},
      }}},
    {"4cead29e-fb60-ef11-8000-c470bd7442f4",
     {"MCX755106AS_HEAT",
      {
          {1, "Temp1"},
          {3, "State3"},
          {4, "LinkState4"},
          {5, "LinkState5"},
          {12, "State12"},
          {13, "State13"},
          {16, "LinkSpeed16"},
          {17, "LinkSpeed17"},
          {20, "State20"},
      }}},
};

extern "C"
{
/** @brief Customize sensor names for PLDM sensors
 *
 *  @param[out] sensorNameTable - The map of UUID to device/sensor names
 *  @return 0 on success, non-zero on failure
 */
int oemNamingSensor(pldm::SensorNameTable& sensorNameTable)
{
    sensorNameTable.insert(customSensorNameTable.begin(),
                           customSensorNameTable.end());

    return 0;
}
}

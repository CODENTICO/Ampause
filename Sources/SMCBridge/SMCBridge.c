#include "SMCBridge.h"
#include <CoreFoundation/CFByteOrder.h>
#include <IOKit/IOKitLib.h>
#include <stddef.h>
#include <string.h>

// The AppleSMC user client takes an 80-byte structure for method 2.
// Only the key-info and value fields are used for these operations.
typedef struct {
    uint32_t key;
    uint8_t reserved[24];
    uint32_t length, format;
    uint8_t attributes, padding[3];
    uint8_t result, status, command, unused;
    uint32_t index;
    uint8_t payload[32];
} Packet;
_Static_assert(sizeof(Packet) == 80 && offsetof(Packet, payload) == 48, "Unexpected AppleSMC layout");

int32_t power_open(uint32_t *connection) {
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) return kIOReturnNotFound;
    kern_return_t result = IOServiceOpen(service, mach_task_self(), 0, connection);
    IOObjectRelease(service);
    return result;
}

void power_close(uint32_t connection) { IOServiceClose(connection); }

static int32_t exchange(io_connect_t connection, const Packet *request, Packet *reply) {
    size_t size = sizeof(*reply);
    kern_return_t code = IOConnectCallStructMethod(connection, 2, request, sizeof(*request), reply, &size);
    if (code != KERN_SUCCESS) return code;
    if (size != sizeof(*reply)) return kIOReturnBadMessageID;
    return reply->result;
}

int32_t power_read(uint32_t connection, uint32_t key, uint32_t *size, uint32_t *type, uint32_t *value) {
    Packet info = { .key = key, .command = 9 }, meta = {0}, reply = {0};
    int32_t code = exchange(connection, &info, &meta);
    if (code != 0) return code;
    *size = meta.length;
    *type = meta.format;
    if (meta.length != 1 && meta.length != 4) return kIOReturnUnsupported;
    Packet read = { .key = key, .length = meta.length, .command = 5 };
    code = exchange(connection, &read, &reply);
    if (code != 0) return code;
    *value = 0;
    memcpy(value, reply.payload, meta.length);
    *value = CFSwapInt32LittleToHost(*value);
    return 0;
}

#include <unistd.h>

// Restrict writes to charge thresholds and the two supported adapter encodings.
int32_t power_write(uint32_t connection, uint32_t key, uint32_t value) {
    if (geteuid() != 0) return kIOReturnNotPrivileged;
    uint32_t length;
    switch (key) {
        case 'CHIE':
        case 'CH0J': {
            uint32_t mask = key == 'CHIE' ? 0x08 : 0x01;
            uint32_t format, current;
            if (value != 0 && value != mask) return kIOReturnBadArgument;
            int32_t result = power_read(connection, key, &length, &format, &current);
            if (result != 0) return result;
            if (length != 1 || format != (key == 'CHIE' ? 'hex_' : 'ui8 ') ||
                (current != 0 && current != mask)) return kIOReturnUnsupported;
            break;
        }
        case 'bfF0':
            if (value != 0 && value != 2) return kIOReturnBadArgument;
            length = 1;
            break;
        case 'bfD0':
        case 'bfE0':
            if (value > 100) return kIOReturnBadArgument;
            length = 4;
            break;
        default: return kIOReturnUnsupported;
    }
    Packet write = { .key = key, .command = 6, .length = length }, response = {0};
    uint32_t bytes = CFSwapInt32HostToLittle(value);
    memcpy(write.payload, &bytes, length);
    return exchange(connection, &write, &response);
}

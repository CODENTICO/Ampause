#pragma once
#include <stdint.h>

int32_t power_open(uint32_t *connection);
void power_close(uint32_t connection);
int32_t power_read(uint32_t connection, uint32_t key, uint32_t *size, uint32_t *type, uint32_t *value);
int32_t power_write(uint32_t connection, uint32_t key, uint32_t value);
int session_listen(const char *path);
int session_accept(int server, uint32_t expected_uid, int wait_ms);
int session_connect(const char *path, uint32_t expected_uid, int expected_pid);

//===----------------------------------------------------------------------===//
// Copyright © 2026-2027 Apple Inc. and the container project authors.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//   https://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//===----------------------------------------------------------------------===//

#ifndef CONTAINER_BHYVE_H
#define CONTAINER_BHYVE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum cbhyve_status {
    CBHYVE_STATUS_STOPPED = 0,
    CBHYVE_STATUS_RUNNING = 1,
    CBHYVE_STATUS_UNKNOWN = 2
} cbhyve_status;

typedef struct cbhyve_vm_config {
    const char *name;
    const char *disk_path;
    const char *bootrom_path;
    const char *network_device;
    const char *console_log_path;
    uint32_t cpus;
    uint64_t memory_mib;
} cbhyve_vm_config;

int cbhyve_vm_start(const cbhyve_vm_config *config, char *error, size_t error_size);
int cbhyve_vm_stop(const char *name, char *error, size_t error_size);
cbhyve_status cbhyve_vm_status(const char *name);
int cbhyve_vm_destroy(const char *name, char *error, size_t error_size);

#ifdef __cplusplus
}
#endif

#endif

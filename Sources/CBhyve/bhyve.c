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

#include "bhyve.h"

#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(__FreeBSD__)
#include <fcntl.h>
#include <spawn.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#endif

static void set_error(char *error, size_t error_size, const char *message) {
    if (error != NULL && error_size > 0) {
        snprintf(error, error_size, "%s", message);
    }
}

static int validate_config(const cbhyve_vm_config *config) {
    if (config == NULL ||
        config->name == NULL ||
        config->name[0] == '\0' ||
        config->disk_path == NULL ||
        config->disk_path[0] == '\0' ||
        config->cpus == 0 ||
        config->memory_mib == 0) {
        return 0;
    }

    for (const char *cursor = config->name; *cursor != '\0'; ++cursor) {
        if (*cursor == '/' || *cursor == '\\') {
            return 0;
        }
    }
    return 1;
}

#if defined(__FreeBSD__)
static const char *pid_directory(void) {
    return "/var/run/bhyve";
}

static int pid_path(const char *name, char *path, size_t path_size) {
    return snprintf(path, path_size, "%s/%s.pid", pid_directory(), name);
}

static int read_pid(const char *name, pid_t *pid) {
    char path[4096];
    if (pid_path(name, path, sizeof(path)) < 0) {
        return -1;
    }

    FILE *file = fopen(path, "r");
    if (file == NULL) {
        return -1;
    }

    long value = 0;
    int result = fscanf(file, "%ld", &value);
    fclose(file);
    if (result != 1 || value <= 0) {
        return -1;
    }

    *pid = (pid_t)value;
    return 0;
}

static int write_pid(const char *name, pid_t pid) {
    mkdir(pid_directory(), 0755);

    char path[4096];
    if (pid_path(name, path, sizeof(path)) < 0) {
        return -1;
    }

    FILE *file = fopen(path, "w");
    if (file == NULL) {
        return -1;
    }

    fprintf(file, "%ld\n", (long)pid);
    fclose(file);
    return 0;
}

int cbhyve_vm_start(const cbhyve_vm_config *config, char *error, size_t error_size) {
    if (!validate_config(config)) {
        set_error(error, error_size, "invalid bhyve VM configuration");
        return -1;
    }

    char pid_path[4096];
    if (pid_path(config->name, pid_path, sizeof(pid_path)) < 0) {
        set_error(error, error_size, "could not build bhyve PID path");
        return -1;
    }

    pid_t pid = fork();
    if (pid < 0) {
        set_error(error, error_size, strerror(errno));
        return -1;
    }

    if (pid == 0) {
        const char *log_path = config->console_log_path;
        if (log_path == NULL || log_path[0] == '\0') {
            log_path = "/dev/null";
        }

        int log_fd = open(log_path, O_WRONLY | O_CREAT | O_APPEND, 0600);
        if (log_fd < 0) {
            _exit(127);
        }
        dup2(log_fd, STDOUT_FILENO);
        dup2(log_fd, STDERR_FILENO);
        if (log_fd > STDERR_FILENO) {
            close(log_fd);
        }
        setsid();

        char memory[64];
        char cpus[32];
        char disk_slot[4096];
        char network_slot[4096];
        char bootrom_slot[4096];
        snprintf(memory, sizeof(memory), "%lluM", (unsigned long long)config->memory_mib);
        snprintf(cpus, sizeof(cpus), "%u", config->cpus);
        snprintf(disk_slot, sizeof(disk_slot), "2,virtio-blk,%s", config->disk_path);
        if (config->network_device != NULL && config->network_device[0] != '\0') {
            snprintf(network_slot, sizeof(network_slot), "3,virtio-net,%s", config->network_device);
        }
        if (config->bootrom_path != NULL && config->bootrom_path[0] != '\0') {
            snprintf(bootrom_slot, sizeof(bootrom_slot), "bootrom,%s", config->bootrom_path);
        }

        if (config->bootrom_path != NULL && config->bootrom_path[0] != '\0') {
            if (config->network_device != NULL && config->network_device[0] != '\0') {
                execl("/usr/sbin/bhyve", "bhyve",
                    "-A", "-H", "-P",
                    "-c", cpus,
                    "-m", memory,
                    "-s", "0,hostbridge",
                    "-s", "31,lpc",
                    "-s", disk_slot,
                    "-s", network_slot,
                    "-l", bootrom_slot,
                    config->name,
                    (char *)NULL);
            } else {
                execl("/usr/sbin/bhyve", "bhyve",
                    "-A", "-H", "-P",
                    "-c", cpus,
                    "-m", memory,
                    "-s", "0,hostbridge",
                    "-s", "31,lpc",
                    "-s", disk_slot,
                    "-l", bootrom_slot,
                    config->name,
                    (char *)NULL);
            }
        } else if (config->network_device != NULL && config->network_device[0] != '\0') {
            execl("/usr/sbin/bhyve", "bhyve",
                "-A", "-H", "-P",
                "-c", cpus,
                "-m", memory,
                "-s", "0,hostbridge",
                "-s", "31,lpc",
                "-s", disk_slot,
                "-s", network_slot,
                config->name,
                (char *)NULL);
        } else {
            execl("/usr/sbin/bhyve", "bhyve",
                "-A", "-H", "-P",
                "-c", cpus,
                "-m", memory,
                "-s", "0,hostbridge",
                "-s", "31,lpc",
                "-s", disk_slot,
                config->name,
                (char *)NULL);
        }

        _exit(127);
    }

    struct timespec delay = {0, 100000000};
    nanosleep(&delay, NULL);

    int child_status = 0;
    pid_t exited = waitpid(pid, &child_status, WNOHANG);
    if (exited == pid) {
        set_error(error, error_size, "bhyve exited during startup");
        return -1;
    }

    if (write_pid(config->name, pid) != 0) {
        set_error(error, error_size, "could not write bhyve PID file");
        kill(pid, SIGTERM);
        return -1;
    }

    return 0;
}

int cbhyve_vm_stop(const char *name, char *error, size_t error_size) {
    pid_t pid;
    if (read_pid(name, &pid) != 0) {
        set_error(error, error_size, "bhyve VM is not running");
        return -1;
    }

    if (kill(pid, SIGTERM) != 0) {
        set_error(error, error_size, strerror(errno));
        return -1;
    }

    return 0;
}

cbhyve_status cbhyve_vm_status(const char *name) {
    if (name == NULL || name[0] == '\0') {
        return CBHYVE_STATUS_UNKNOWN;
    }

    pid_t pid;
    if (read_pid(name, &pid) != 0) {
        return CBHYVE_STATUS_STOPPED;
    }

    if (kill(pid, 0) == 0) {
        return CBHYVE_STATUS_RUNNING;
    }
    return errno == ESRCH ? CBHYVE_STATUS_STOPPED : CBHYVE_STATUS_UNKNOWN;
}

int cbhyve_vm_destroy(const char *name, char *error, size_t error_size) {
    pid_t pid;
    if (read_pid(name, &pid) == 0) {
        kill(pid, SIGTERM);
    }

    char path[4096];
    if (pid_path(name, path, sizeof(path)) < 0) {
        set_error(error, error_size, "could not build bhyve PID path");
        return -1;
    }
    if (unlink(path) != 0 && errno != ENOENT) {
        set_error(error, error_size, strerror(errno));
        return -1;
    }
    return 0;
}
#else
int cbhyve_vm_start(const cbhyve_vm_config *config, char *error, size_t error_size) {
    (void)config;
    set_error(error, error_size, "bhyve is only available on FreeBSD");
    return -1;
}

int cbhyve_vm_stop(const char *name, char *error, size_t error_size) {
    (void)name;
    set_error(error, error_size, "bhyve is only available on FreeBSD");
    return -1;
}

cbhyve_status cbhyve_vm_status(const char *name) {
    (void)name;
    return CBHYVE_STATUS_UNKNOWN;
}

int cbhyve_vm_destroy(const char *name, char *error, size_t error_size) {
    (void)name;
    set_error(error, error_size, "bhyve is only available on FreeBSD");
    return -1;
}
#endif

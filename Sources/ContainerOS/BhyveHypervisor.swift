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

import CBhyve
import Foundation

public struct BhyveVMConfiguration: Sendable {
    public let name: String
    public let diskPath: String
    public let bootROMPath: String?
    public let networkDevice: String?
    public let consoleLogPath: String?
    public let cpus: UInt32
    public let memoryMiB: UInt64

    public init(
        name: String,
        diskPath: String,
        bootROMPath: String? = nil,
        networkDevice: String? = nil,
        consoleLogPath: String? = nil,
        cpus: UInt32,
        memoryMiB: UInt64
    ) {
        self.name = name
        self.diskPath = diskPath
        self.bootROMPath = bootROMPath
        self.networkDevice = networkDevice
        self.consoleLogPath = consoleLogPath
        self.cpus = cpus
        self.memoryMiB = memoryMiB
    }
}

public enum BhyveVMStatus: Sendable {
    case stopped
    case running
    case unknown
}

public protocol HypervisorLifecycle: Sendable {
    func start(_ configuration: BhyveVMConfiguration) throws
    func stop(name: String) throws
    func status(name: String) -> BhyveVMStatus
    func destroy(name: String) throws
}

public enum BhyveHypervisorError: Error, Equatable, CustomStringConvertible {
    case invalidConfiguration(String)
    case nativeError(String)
    case unsupportedHost

    public var description: String {
        switch self {
        case .invalidConfiguration(let message):
            return "Invalid bhyve VM configuration: \(message)"
        case .nativeError(let message):
            return message
        case .unsupportedHost:
            return "bhyve is available only on FreeBSD"
        }
    }
}

public struct BhyveHypervisor: HypervisorLifecycle {
    public init() {}

    public func start(_ configuration: BhyveVMConfiguration) throws {
        guard isValid(configuration) else {
            throw BhyveHypervisorError.invalidConfiguration(
                "name and disk are required; cpus and memory must be positive")
        }

        #if os(FreeBSD)
        var config = cbhyve_vm_config(
            name: nil,
            disk_path: nil,
            bootrom_path: nil,
            network_device: nil,
            console_log_path: nil,
            cpus: configuration.cpus,
            memory_mib: configuration.memoryMiB
        )

        var error = [CChar](repeating: 0, count: 1024)
        let result = configuration.name.withCString { name in
            config.name = name
            return configuration.diskPath.withCString { disk in
                config.disk_path = disk
                return withOptionalCString(configuration.bootROMPath) { bootROM in
                    config.bootrom_path = bootROM
                    return withOptionalCString(configuration.networkDevice) { network in
                        config.network_device = network
                        return withOptionalCString(configuration.consoleLogPath) { console in
                            config.console_log_path = console
                            return error.withUnsafeMutableBufferPointer { buffer in
                                cbhyve_vm_start(&config, buffer.baseAddress, buffer.count)
                            }
                        }
                    }
                }
            }
        }
        if result != 0 {
            throw BhyveHypervisorError.nativeError(nativeErrorMessage(error))
        }
        #else
        throw BhyveHypervisorError.unsupportedHost
        #endif
    }

    public func stop(name: String) throws {
        #if os(FreeBSD)
        var error = [CChar](repeating: 0, count: 1024)
        let result = name.withCString { namePointer in
            error.withUnsafeMutableBufferPointer { buffer in
                cbhyve_vm_stop(namePointer, buffer.baseAddress, buffer.count)
            }
        }
        if result != 0 {
            throw BhyveHypervisorError.nativeError(nativeErrorMessage(error))
        }
        #else
        throw BhyveHypervisorError.unsupportedHost
        #endif
    }

    public func status(name: String) -> BhyveVMStatus {
        #if os(FreeBSD)
        return name.withCString { namePointer in
            switch cbhyve_vm_status(namePointer) {
            case CBHYVE_STATUS_RUNNING:
                return .running
            case CBHYVE_STATUS_STOPPED:
                return .stopped
            default:
                return .unknown
            }
        }
        #else
        return .unknown
        #endif
    }

    public func destroy(name: String) throws {
        #if os(FreeBSD)
        var error = [CChar](repeating: 0, count: 1024)
        let result = name.withCString { namePointer in
            error.withUnsafeMutableBufferPointer { buffer in
                cbhyve_vm_destroy(namePointer, buffer.baseAddress, buffer.count)
            }
        }
        if result != 0 {
            throw BhyveHypervisorError.nativeError(nativeErrorMessage(error))
        }
        #else
        throw BhyveHypervisorError.unsupportedHost
        #endif
    }

    private func isValid(_ configuration: BhyveVMConfiguration) -> Bool {
        !configuration.name.isEmpty &&
            !configuration.diskPath.isEmpty &&
            configuration.cpus > 0 &&
            configuration.memoryMiB > 0
    }

    private func nativeErrorMessage(_ bytes: [CChar]) -> String {
        String(cString: bytes)
    }
}

private func withOptionalCString<Result>(
    _ value: String?,
    _ body: (UnsafePointer<CChar>?) throws -> Result
) rethrows -> Result {
    guard let value else {
        return try body(nil)
    }
    return try value.withCString(body)
}

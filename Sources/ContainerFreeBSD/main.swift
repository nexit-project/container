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

import ContainerOS
import Foundation

func usage() {
    FileHandle.standardError.write(Data(
        """
        Usage:
          container-freebsd status <name>
          container-freebsd start <name> <disk> [bootrom] [network-device] [log]
          container-freebsd stop <name>
          container-freebsd destroy <name>

        Optional resources:
          --cpus <count>
          --memory-mib <count>
        """.utf8
    ))
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard !arguments.isEmpty else {
    usage()
    exit(2)
}

func option(_ name: String, default defaultValue: UInt64) -> UInt64 {
    guard let index = arguments.firstIndex(of: name),
          arguments.indices.contains(index + 1),
          let value = UInt64(arguments[index + 1]) else {
        return defaultValue
    }
    return value
}

let hypervisor = BhyveHypervisor()
do {
    switch arguments[0] {
    case "status":
        guard arguments.count == 2 else {
            usage()
            exit(2)
        }
        print(hypervisor.status(name: arguments[1]))
    case "start":
        guard arguments.count >= 3 else {
            usage()
            exit(2)
        }
        let configuration = BhyveVMConfiguration(
            name: arguments[1],
            diskPath: arguments[2],
            bootROMPath: arguments.count > 3 ? arguments[3] : nil,
            networkDevice: arguments.count > 4 ? arguments[4] : nil,
            consoleLogPath: arguments.count > 5 ? arguments[5] : nil,
            cpus: UInt32(option("--cpus", default: 2)),
            memoryMiB: option("--memory-mib", default: 2048)
        )
        try hypervisor.start(configuration)
        print("started \(configuration.name)")
    case "stop":
        guard arguments.count == 2 else {
            usage()
            exit(2)
        }
        try hypervisor.stop(name: arguments[1])
        print("stopped \(arguments[1])")
    case "destroy":
        guard arguments.count == 2 else {
            usage()
            exit(2)
        }
        try hypervisor.destroy(name: arguments[1])
        print("destroyed \(arguments[1])")
    default:
        usage()
        exit(2)
    }
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}

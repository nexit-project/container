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

import Testing
import ContainerOS

@Suite("Bhyve hypervisor")
struct BhyveHypervisorTests {
    @Test("Rejects invalid VM configuration")
    func rejectsInvalidConfiguration() throws {
        let hypervisor = BhyveHypervisor()
        let configuration = BhyveVMConfiguration(
            name: "",
            diskPath: "",
            cpus: 0,
            memoryMiB: 0
        )

        #expect(throws: BhyveHypervisorError.invalidConfiguration(
            "name and disk are required; cpus and memory must be positive"
        )) {
            try hypervisor.start(configuration)
        }
    }

    @Test("Reports unknown status outside FreeBSD")
    func reportsUnknownOutsideFreeBSD() {
        #if !os(FreeBSD)
        let hypervisor = BhyveHypervisor()
        #expect(hypervisor.status(name: "test") == .unknown)
        #endif
    }
}

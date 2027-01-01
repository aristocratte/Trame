// How the memory of a virtual machine is hidden from its host, by processors that can do it.

extension Setting where Value == String {
    /// AMD: `std`, `es`, `snp`. Empty: its memory is not encrypted.
    public static var memoryEncryption: Setting { Setting("amd-sev", .main, fallback: "", spelled: .text) }
    /// Intel: `tdx`. Empty: its memory is not encrypted. Proxmox VE 9.1 and later.
    public static var intelMemoryEncryption: Setting { Setting("intel-tdx", .main, fallback: "", spelled: .text) }
}

// These only mean something once the memory is encrypted.
extension Setting where Value == Bool {
    /// AMD: the host may look into the machine to debug it.
    public static var allowsMemoryDebugging: Setting { Setting("amd-sev", .field("no-debug"), fallback: true, spelled: .ban) }
    /// AMD, except `snp`: other machines may use the same key.
    public static var allowsMemoryKeySharing: Setting { Setting("amd-sev", .field("no-key-sharing"), fallback: true, spelled: .ban) }
    /// AMD, `snp` only: it may run on a host whose cores do two things at once.
    public static var allowsSharedCores: Setting { Setting("amd-sev", .field("allow-smt"), fallback: true, spelled: .flag) }
    /// AMD: the kernel it starts can be checked from outside.
    public static var measuresKernel: Setting { Setting("amd-sev", .field("kernel-hashes"), fallback: false, spelled: .flag) }

    /// Intel: it can prove what it is to somebody outside.
    public static var provesEncryption: Setting { Setting("intel-tdx", .field("attestation"), fallback: true, spelled: .flag) }
}

extension Setting where Value == Int {
    /// Intel: where the service of the host that signs these proofs listens.
    public static var proofServiceID: Setting { Setting("intel-tdx", .field("vsock-cid"), fallback: 2, spelled: .count) }
    public static var proofServicePort: Setting { Setting("intel-tdx", .field("vsock-port"), fallback: 4050, spelled: .count) }
}

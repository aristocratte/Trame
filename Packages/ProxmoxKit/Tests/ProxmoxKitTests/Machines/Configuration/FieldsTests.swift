import Testing
@testable import ProxmoxKit

struct FieldsTests {
    @Test(arguments: [
        "local-lvm:vm-109-disk-0,size=32G", "name=eth0,bridge=vmbr0,ip=192.168.1.74/24", "host,flags=+aes;-pcid", "none,media=cdrom",
        "enabled=1", "0", "u=a=b", "",
    ])
    func `what is read is written back as it was`(text: String) {
        #expect(Fields(text).text == text)
    }

    @Test func `changing a value keeps its place, and the values nobody knows`() {
        var fields = Fields("local-lvm:vm-110-disk-1,cache=none,future=1,size=80G")
        fields["cache"] = "writeback"
        fields["ssd"] = "1"
        fields["size"] = nil
        fields.main = "nas:vm-110-disk-1"
        #expect(fields.text == "nas:vm-110-disk-1,cache=writeback,future=1,ssd=1")
        #expect(fields.names == ["cache", "future", "ssd"])
    }

    @Test func `the main value comes first`() {
        var fields = Fields("flags=+aes")
        fields.main = "host"
        #expect(fields.text == "host,flags=+aes")
    }

    /// It would start another value.
    @Test func `a comma cannot slip into a value`() {
        var fields = Fields("local-lvm:8,ssd=1")
        fields["mp"] = "/srv,ro=1\n"
        #expect(fields.text == "local-lvm:8,ssd=1,mp=/srvro=1")
    }
}

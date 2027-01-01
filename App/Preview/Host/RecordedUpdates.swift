import ProxmoxKit

/// The updates that waited on `aris` on 27 December 2026, a line for each family: who makes it, from which version, to which, its packages, what the first one is.
nonisolated enum RecordedUpdates {
    static let all: [PackageUpdate] = lines.split(separator: "\n").flatMap { line in
        let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        return parts[3].split(separator: " ").enumerated().map { index, name in
            PackageUpdate(name: String(name), summary: index == 0 ? parts[4] : "", origin: parts[0], installed: parts[1].isEmpty ? nil : DebianVersion(parts[1]), available: DebianVersion(parts[2]))
        }
    }

    private static let lines = """
        Debian|2.6.1|2.6.2|apt apt-utils libapt-pkg6.0|commandline package manager
        Debian|12.4+deb12u8|12.4+deb12u15|base-files|Debian base system miscellaneous files
        Debian|5.2.15-2+b7|5.2.15-2+b13|bash|GNU Bourne Again SHell
        Debian|1:9.18.28-1~deb12u2|1:9.18.49-1~deb12u3|bind9-host bind9-libs bind9-dnsutils|DNS Lookup Utility
        Debian|1:2.38.1-5+deb12u2|1:2.38.1-5+deb12u4|bsdutils|basic utilities from 4.4BSD-Lite
        Debian|6.2-1+deb12u1|6.2-1+deb12u2|btrfs-progs|Checksumming Copy on Write Filesystem utilities
        Debian|1:1.35.0-4+b3|1:1.35.0-4+deb12u1+b1|busybox|Tiny utilities for small and embedded systems
        Debian|20230311|20250419~deb12u2|ca-certificates|Common CA certificates
        Debian|4.3-2+deb12u1|4.3-2+deb12u3|chrony|Versatile implementation of the Network Time Protocol
        Debian|2:7.0-2|2:7.0-2+deb12u1|cifs-utils|Common Internet File System utilities
        Debian|3.17.1-2|3.17.1-2+deb12u2|criu|checkpoint and restore in userspace
        Debian|1.14.10-1~deb12u1|1.14.10-1~deb12u2|dbus libdbus-1-3 dbus-bin dbus-daemon dbus-system-bus-common dbus-session-bus-common|simple interprocess messaging system (system message bus)
        Debian|2023.3+deb12u1|2023.3+deb12u2|debian-archive-keyring|GnuPG archive keys of the Debian archive
        Debian|0.58+deb12u3|0.58+deb12u7|distro-info-data|information about the distributions' releases (data files)
        Debian|2.38.1-5+deb12u2|2.38.1-5+deb12u4|fdisk mount util-linux libfdisk1 libmount1 eject bsdextrautils util-linux-extra libuuid1 libblkid1 libsmartcols1|collection of partitioning utilities
        Debian|1.009~3.4.1+dfsg-3|1.009~3.4.1+dfsg-3+deb12u2|fonts-glyphicons-halflings|icons made for smaller graphic
        Debian|12.2.0-14|12.2.0-14+deb12u1|gcc-12-base libgcc-s1 libstdc++6|GCC, the GNU Compiler Collection (base package)
        Debian|2.2.40-1.1|2.2.40-1.1+deb12u2|gpg gnupg gpgv gpgsm dirmngr gpgconf gpg-agent gnupg-l10n gnupg-utils gpg-wks-client gpg-wks-server|GNU Privacy Guard -- minimalist public key operations
        Debian|2:2.4-2+deb12u1|2:2.4-2+deb12u3|inetutils-telnet|telnet client
        Debian|1.65.2|1.65.2+deb12u1|init init-system-helpers|metapackage ensuring an init system is installed
        Debian|0.142+deb12u1|0.142+deb12u3|initramfs-tools initramfs-tools-core|generic modular initramfs generator (automation)
        Debian|3.6.2-1+deb12u2|3.6.2-1+deb12u5|libarchive13|Multi-format archive and compression library (shared library)
        Debian|0.8-10|0.8-10+deb12u1|libavahi-common3 libavahi-client3 libavahi-common-data|Avahi common library
        Debian|1:1.1.0-1|1:1.1.2-0+deb12u1|libbpf1|eBPF helper library (shared library)
        Debian|1.0.9-2+b6|1.0.9-2+deb12u1|libbrotli1|library implementing brotli encoder and decoder (shared libraries)
        Debian|0.29-3|0.29-4~deb13u1~deb12u1|libbytes-random-secure-perl|Perl extension to generate cryptographically-secure random bytes
        Debian|2.36-9+deb12u9|2.36-9+deb12u15|libc6 locales libc-bin libc-l10n|GNU C Library: Shared libraries
        Debian|1:2.66-4|1:2.66-4+deb12u3+b1|libcap2 libcap2-bin|POSIX 1003.1e capabilities (library)
        Debian|2.1.12-stable-8|2.1.12-stable-8+deb12u1|libevent-2.1-7 libevent-core-2.1-7|Asynchronous event notification library
        Debian|2.5.0-1+deb12u1|2.5.0-1+deb12u6|libexpat1|XML parsing C library - runtime library
        Debian|0.34-3|0.34-4~deb12u1|libfile-find-rule-perl|module to search for files based on rules
        Debian|2.12.1+dfsg-5+deb12u3|2.12.1+dfsg-5+deb12u4|libfreetype6|FreeType 2 font engine, shared library files
        Debian|22.3.6-1+deb12u1|22.3.6-1+deb12u2|libgbm1|generic buffer management API -- runtime
        Debian|1.10.1-3|1.10.1-3+deb12u1|libgcrypt20|LGPL Crypto library - runtime library
        Debian|2.74.6-2+deb12u4|2.74.6-2+deb12u9|libglib2.0-0|GLib library of C routines
        Debian|3.7.9-2+deb12u3|3.7.9-2+deb12u7|libgnutls30 gnutls-bin libgnutlsxx30 libgnutls-dane0|GNU TLS library - main runtime library
        Debian|1.3.14-1|1.3.14-1+deb12u1|libgraphite2-3|Font rendering engine for Complex Scripts -- library
        Debian|1.22.0-3+deb12u2|1.22.0-3+deb12u7|libgstreamer-plugins-base1.0-0|GStreamer libraries from the "base" set
        Debian|1.22.0-2|1.22.0-2+deb12u1|libgstreamer1.0-0|Core GStreamer libraries and elements
        Debian|3.81-1|3.81-1+deb12u1|libhtml-parser-perl|collection of modules that parse HTML text documents
        Debian|6.16-1|6.16-1+deb13u1~deb12u1|libhttp-daemon-perl|simple http server class
        Debian|72.1-3|72.1-3+deb12u1|libicu72|International Components for Unicode
        Debian|3.4.1+dfsg-3|3.4.1+dfsg-3+deb12u2|libjs-bootstrap|HTML, CSS and JS framework
        Debian|4.030-2+b1|4.040-1~deb12u1|libjson-xs-perl|module for manipulating JSON-formatted data (C/XS-accelerated)
        Debian|1.20.1-2+deb12u2|1.20.1-2+deb12u5|libkrb5-3 krb5-locales libk5crypto3 libkrb5support0 libgssapi-krb5-2|MIT Kerberos runtime libraries
        Debian|2:2.6.2+samba4.17.12+dfsg-0+deb12u1|2:2.6.2+samba4.17.12+dfsg-0+deb12u5|libldb2|LDAP-like embedded database - shared library
        Debian|1.36-1|1.36-1+deb12u1|libnet-dns-perl|module to perform DNS queries
        Debian|1.52.0-1+deb12u2|1.52.0-1+deb12u3|libnghttp2-14|library implementing HTTP/2 protocol (shared library)
        Debian|2:3.87.1-1+deb12u1|2:3.87.1-1+deb12u4|libnss3|Network Security Service libraries
        Debian|1.5.2-6+deb12u1|1.5.2-6+deb12u3|libpam-modules libpam0g libpam-runtime libpam-modules-bin|Pluggable Authentication Modules for PAM
        Debian|10.42-1|10.42-1+deb12u2|libpcre2-8-0 libpcre2-16-0|New Perl Compatible Regular Expression Library- 8 bit runtime files
        Debian|1.6.39-2|1.6.39-2+deb12u6|libpng16-16|PNG library - runtime (version 1.6)
        Debian|3.21.12-3|3.21.12-3+deb12u1|libprotobuf32 python3-protobuf|protocol buffers C++ library
        Debian||2.0.6-2|libqb-tools|high performance client server features library (tools)
        Debian|5.15.8+dfsg-11+deb12u2|5.15.8+dfsg-11+deb12u3|libqt5dbus5 libqt5core5a libqt5network5|Qt 5 D-Bus module
        Debian|0.11.0-1+b1|0.11.0-1+deb12u3|librabbitmq4|AMQP client library written in C
        Debian|2.1.28+dfsg-10|2.1.28+dfsg-10+deb12u1|libsasl2-2 libsasl2-modules-db|Cyrus SASL - authentication abstraction library
        Debian|1.2.0-1|1.2.0-1+deb12u1|libsndfile1|Library for reading/writing audio files
        Debian|1.10.0-3+b1|1.10.0-3+deb12u1|libssh2-1|SSH2 client-side library
        Debian|3.0.20-1~deb12u2|3.0.22-1~deb12u2|libssl3 openssl|Secure Sockets Layer toolkit - shared libraries
        Debian|4.19.0-2|4.19.0-2+deb12u1|libtasn1-6|Manage ASN.1 structures (runtime)
        Debian|1.17.1-2+deb12u2|1.17.1-2+deb12u4|libunbound8|library implementing DNS resolution and validation
        Debian|2.0207+dfsg+really+2.0134-1+b1|2.0207+dfsg+really+2.0134-1+deb12u1|libxml-libxml-perl|Perl interface to the libxml2 library
        Debian|2.46-4|2.46-4+deb12u1|libxml-parser-perl|Perl module for parsing XML files
        Debian|2.9.14+dfsg-1.3~deb12u1|2.9.14+dfsg-1.3~deb12u6|libxml2|GNOME XML library
        Debian|1.1.35-1|1.1.35-1+deb12u4|libxslt1.1 xsltproc|XSLT 1.0 processing library - runtime library
        Debian|0.86+ds-1|0.86+ds-1+deb12u1|libyaml-libyaml-perl|Perl interface to libyaml, a YAML implementation
        Debian|4.9|4.12.1~deb12u1|linux-base|Linux image base package
        Debian|1:4.13+dfsg1-1+b1|1:4.13.1+dfsg1-0+deb12u1|login passwd uidmap libsubid4|system login tools
        Debian|1.47.0-2|1.47.0-2+b2|logsave e2fsprogs libss2 libext2fs2 libcom-err2|save the output of a command in a log file
        Debian|1:2.6.2-4|1:2.6.2-4+deb12u1|nfs-common libnfsidmap1|NFS support files common to client and server
        Debian|5.36.0-7+deb12u3|5.36.0-7+deb12u4|perl libperl5.36 perl-base perl-modules-5.36|Larry Wall's Practical Extraction and Report Language
        Debian|0.20.4-3|0.20.4-3+deb12u1|python3-httplib2|comprehensive HTTP client library written for Python3
        Debian|2.6.0-1|2.6.0-1+deb12u1|python3-jwt|Python 3 implementation of JSON Web Token
        Debian|66.1.1-1|66.1.1-1+deb12u2|python3-setuptools python3-pkg-resources|Python3 Distutils Enhancements
        Debian|1.26.12-1|1.26.12-1+deb12u4|python3-urllib3|HTTP library with thread-safe connection pooling for Python3
        Debian|3.11.2-6+deb12u4|3.11.2-6+deb12u9|python3.11 python3.11-minimal libpython3.11-minimal libpython3.11-stdlib|Interactive high-level object-oriented language (version 3.11)
        Debian|3.2.7-1|3.5.0+ds1-0+deb12u1|rsync|fast, versatile, remote (and local) file-copying tool
        Debian|4.9-1|4.9-1+deb12u1|sed|GNU stream editor for filtering/transforming text
        Debian|2:4.17.12+dfsg-0+deb12u1|2:4.17.12+dfsg-0+deb12u5|smbclient libsmbclient samba-libs samba-common libwbclient0|command-line SMB/CIFS clients for Unix
        Debian|3.40.1-2+deb12u1|3.40.1-2+deb12u2|sqlite3 libsqlite3-0|Command line interface for SQLite 3
        Debian|252.31-1~deb12u1|252.39-1~deb12u2|systemd libsystemd0 udev systemd-boot libudev1 systemd-sysv systemd-boot-efi libnss-systemd libpam-systemd libsystemd-shared|system and service manager
        Debian|2024a-0+deb12u1|2026f-0+deb12u1|tzdata|time zone and daylight-saving time data
        Debian|3.0043+nmu1|3.0043+nmu1+deb12u1|ucf|Update Configuration File(s): preserve user changes to config files
        Debian|2:9.0.1378-2|2:9.0.1378-2+deb12u2|vim-tiny vim-common|Vi IMproved - enhanced vi editor - compact version
        Debian|1.21.3-1+b2|1.21.3-1+deb12u1|wget|retrieves files from the web
        Debian|5.4.1-0.2|5.4.1-1+deb12u2|xz-utils liblzma5|XZ-format compression utilities
        Debian|1:1.2.13.dfsg-1|1:1.2.13.dfsg-1+deb12u1|zlib1g|compression library - runtime
        Debian|1.5.4+dfsg2-5|1.5.4+dfsg2-5+deb12u1|zstd libzstd1|fast lossless compression algorithm -- CLI tool
        Proxmox|3.1.7-pve3|3.1.10-pve2~bpo12+1|corosync libquorum5 libcfg7 libcpg4 libcmap4 libvotequorum8 libcorosync-common4|cluster engine daemon and utilities
        Proxmox|2.06-13+pmx2|2.06-13+pmx7|grub-efi-amd64 grub-common grub-pc-bin grub2-common proxmox-grub grub-efi-amd64-bin|GRand Unified Bootloader, version 2 (EFI-AMD64 version)
        Proxmox|1+2.06+13+pmx2|1+2.06+13+pmx7|grub-efi-amd64-signed|GRand Unified Bootloader, version 2 (amd64 UEFI signed by Debian)
        Proxmox|7.0.0-5|7.0.0-7|libjs-extjs|cross-browser JavaScript library
        Proxmox|1.28-pve1|1.30-pve2|libknet1 libnozzle1|kronosnet core switching implementation
        Proxmox|1.5.1|1.6.0|libproxmox-acme-perl libproxmox-acme-plugins|Proxmox ACME integration perl library
        Proxmox|1.4.1|1.5.2|libproxmox-backup-qemu0|Proxmox Backup Server client library for QEMU
        Proxmox|0.10.0|0.11.3|libpve-network-perl libpve-network-api-perl|Proxmox VE's SDN (Software Defined Network) stack
        Proxmox|0.9.6+pve1|0.9.7+pve1|libtpms0|TPM emulation library
        Proxmox|3.1|3.3|proxmox-archive-keyring|Proxmox APT archive keyring
        Proxmox|3.2.9-1|3.4.9-1|proxmox-backup-client proxmox-backup-file-restore|Proxmox Backup Client tools
        Proxmox|0.6.1|0.7.0|proxmox-backup-restore-image|Kernel/initramfs images for Proxmox Backup single-file restore.
        Proxmox|0.6.0|0.7.1|proxmox-firewall|Proxmox's nftables-based firewall written in rust
        Proxmox|6.8.12-4|6.8.12-43|proxmox-kernel-6.8|Latest Proxmox Kernel Image
        Proxmox||6.8.12-43|proxmox-kernel-6.8.12-43-pve-signed|Proxmox Kernel Image (signed)
        Proxmox|8.1.0|8.1.4|proxmox-kernel-helper|Function for various kernel maintenance tasks.
        Proxmox|0.3.1|0.3.3|proxmox-mail-forward|Proxmox mail forward helper
        Proxmox|1.4.0|1.5|proxmox-mini-journalreader|Minimal systemd Journal Reader
        Proxmox|0.6.7|0.6.8|proxmox-offline-mirror-docs proxmox-offline-mirror-helper|Proxmox offline repository mirror and subscription key manager
        Proxmox|8.3.1|8.4.2|pve-docs|Proxmox VE Documentation
        Proxmox|0.7.2|0.7.4|pve-esxi-import-tools|Tools to allow importing VMs from ESXi hosts
        Proxmox|3.14-1|3.16-3|pve-firmware|Binary firmware code for the pve-kernel
        Proxmox|4.0.6|4.0.7|pve-ha-manager|Proxmox VE HA Manager
        Proxmox|3.3.1|3.4.5|pve-i18n|Internationalization support for Proxmox VE
        Proxmox|5.3.0-3|5.5.0-2|pve-xtermjs|HTML/TypeScript based fully-featured terminal for Proxmox projects
        Proxmox|1+15.8+1+pmx1|1+16.1+2+pmx1~bpo12+1|shim-helpers-amd64-signed|boot loader to chain-load signed boot loaders (signed by Proxmox)
        Proxmox|1.44+pmx1+15.8-1+pmx1|1.51+pmx1~bpo12+1+16.1-2+pmx1~bpo12+1|shim-signed shim-signed-common|Secure Boot chain-loading bootloader (Microsoft-signed binary)
        Proxmox|15.8-1+pmx1|16.1-2+pmx1~bpo12+1|shim-unsigned|boot loader to chain-load signed boot loaders under Secure Boot
        Proxmox|3.3.0|3.3.1|spiceterm|SPICE Terminal Emulator
        Proxmox|2.2.6-pve1|2.2.10-pve1|spl zfs-zed zfs-initramfs zfsutils-linux libzfs4linux libuutil3linux libzpool5linux libnvpair3linux|Solaris Porting Layer user-space utilities for Linux (dummy)
        Tailscale|1.104.5|1.106.6|tailscale|The easiest, most secure, cross platform way to use WireGuard + oauth2 + 2FA/SSO
        cloudflared|2025.9.1|2026.12.2|cloudflared|Cloudflare Tunnel daemon
        """
}

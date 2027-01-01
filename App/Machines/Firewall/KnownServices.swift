import ProxmoxKit

nonisolated extension Service {
    /// Those Proxmox comes with. It describes them in English, and does not say their ports.
    static let known: [String: Service] = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })

    static let all: [Service] = [
        .init("SSH", "Connexion à distance", "TCP 22", .remote),
        .init("Telnet", "Terminal sans chiffrement", "TCP 23", .remote),
        .init("Telnets", "Terminal Telnet chiffré", "TCP 992", .remote),

        .init("HTTP", "Sites web", "TCP 80", .web),
        .init("HTTPS", "Sites web chiffrés", "TCP 443", .web),
        .init("HTTP/3", "Sites web en QUIC", "UDP 443", .web),
        .init("Web", "Sites web, chiffrés ou non", "TCP 80, 443", .web),
        .init("Webcache", "Proxy web", "TCP 8080", .web),
        .init("Squid", "Proxy web Squid", "TCP 3128", .web),
        .init("ICPV2", "Caches Squid entre eux", "UDP 3130", .web),
        .init("Webmin", "Administration Webmin", "TCP 10000", .web),
        .init("PMG", "Proxmox Mail Gateway", "TCP 8006", .web),

        .init("DNS", "Noms de domaine", "TCP, UDP 53", .network),
        .init("MDNS", "Noms sur le réseau local, Bonjour", "UDP 5353", .network),
        .init("Ping", "Savoir si la machine répond", "ICMP", .network),
        .init("Trcrt", "Traceroute", "UDP 33434 à 33524, ICMP", .network),
        .init("DHCPfwd", "Relais DHCP", "UDP 67, 68", .network),
        .init("DHCPv6", "Adresses IPv6 automatiques", "UDP 546, 547", .network),
        .init("NeighborDiscovery", "Découverte des voisins IPv6", "ICMPv6", .network),
        .init("BGP", "Routage BGP", "TCP 179", .network),
        .init("OSPF", "Routage OSPF", "OSPF", .network),
        .init("RIP", "Routage RIP", "UDP 520", .network),
        .init("RNDC", "Pilotage de BIND", "TCP 953", .network),
        .init("Whois", "À qui est un domaine", "TCP 43", .network),
        .init("Auth", "Identification identd", "TCP 113", .network),

        .init("OpenVPN", "VPN OpenVPN", "UDP 1194", .tunnel),
        .init("IPsec", "VPN IPsec", "UDP 500, ESP", .tunnel),
        .init("IPsecah", "VPN IPsec, en-tête AH", "UDP 500, AH", .tunnel),
        .init("IPsecnat", "VPN IPsec derrière un NAT", "UDP 500, 4500, ESP", .tunnel),
        .init("L2TP", "VPN L2TP", "UDP 1701", .tunnel),
        .init("PPtP", "VPN PPTP", "TCP 1723, GRE", .tunnel),
        .init("GRE", "Tunnels GRE", "GRE", .tunnel),
        .init("IPIP", "Tunnels IP dans IP", "IPIP", .tunnel),
        .init("SixXS", "Tunnels IPv6 SixXS", "", .tunnel),

        .init("SMB", "Partage de fichiers Windows", "TCP 139, 445", .files),
        .init("SMBswat", "Administration de Samba", "TCP 901", .files),
        .init("FTP", "Transfert de fichiers", "TCP 21", .files),
        .init("TFTP", "Transfert de fichiers au démarrage", "UDP 69", .files),
        .init("Rsync", "Synchronisation de fichiers", "TCP 873", .files),
        .init("Git", "Dépôts Git", "TCP 9418", .files),
        .init("SVN", "Dépôts Subversion", "TCP 3690", .files),
        .init("CVS", "Dépôts CVS", "TCP 2401", .files),
        .init("Ceph", "Stockage réparti Ceph", "TCP 3300, 6789, 6800 à 7300", .files),
        .init("PBS", "Proxmox Backup Server", "TCP 8007", .files),
        .init("Amanda", "Sauvegardes Amanda", "TCP, UDP 10080", .files),
        .init("BitTorrent", "BitTorrent 3.1 et avant", "TCP 6881 à 6889, UDP 6881", .files),
        .init("BitTorrent32", "BitTorrent 3.2 et après", "TCP 6881 à 6999, UDP 6881", .files),
        .init("GNUnet", "Échanges entre pairs GNUnet", "TCP, UDP 1080, 2086", .files),
        .init("DAAP", "Musique partagée par iTunes", "TCP, UDP 3689", .files),

        .init("MySQL", "Base MySQL ou MariaDB", "TCP 3306", .database),
        .init("PostgreSQL", "Base PostgreSQL", "TCP 5432", .database),
        .init("MSSQL", "Base Microsoft SQL Server", "TCP 1433", .database),

        .init("RDP", "Bureau à distance Windows", "TCP 3389", .screen),
        .init("VNC", "Écrans VNC", "TCP 5900 à 5999", .screen),
        .init("VNCL", "Visionneuse VNC en écoute", "TCP 5500", .screen),
        .init("SPICEproxy", "Écrans SPICE de Proxmox", "TCP 3128", .screen),
        .init("Citrix", "Bureau Citrix", "TCP 1494, 2598, UDP 1604", .screen),
        .init("PCA", "Symantec pcAnywhere", "TCP 5631, UDP 5632", .screen),

        .init("Mail", "Envoi du courrier, tous les ports", "TCP 25, 465, 587", .mail),
        .init("SMTP", "Courrier entre serveurs", "TCP 25", .mail),
        .init("SMTPS", "Envoi du courrier, chiffré", "TCP 465", .mail),
        .init("Submission", "Envoi du courrier par les personnes", "TCP 587", .mail),
        .init("IMAP", "Lecture du courrier", "TCP 143", .mail),
        .init("IMAPS", "Lecture du courrier, chiffrée", "TCP 993", .mail),
        .init("POP3", "Relève du courrier", "TCP 110", .mail),
        .init("POP3S", "Relève du courrier, chiffrée", "TCP 995", .mail),
        .init("SPAMD", "Antispam SpamAssassin", "TCP 783", .mail),
        .init("Razor", "Antispam Razor", "TCP 2703", .mail),
        .init("DCC", "Antispam DCC", "TCP 6277", .mail),

        .init("LDAP", "Annuaire", "TCP 389", .people),
        .init("LDAPS", "Annuaire chiffré", "TCP 636", .people),
        .init("Finger", "Annuaire Finger", "TCP 79", .people),
        .init("HKP", "Serveur de clés OpenPGP", "TCP 11371", .people),
        .init("IRC", "Discussions IRC", "TCP 6667", .people),
        .init("ICQ", "Messagerie ICQ", "TCP 5190", .people),
        .init("MSNP", "Messagerie Microsoft", "TCP 1863", .people),
        .init("NNTP", "Forums Usenet", "TCP 119", .people),
        .init("NNTPS", "Forums Usenet, chiffrés", "TCP 563", .people),

        .init("NTP", "Mise à l’heure", "UDP 123", .clock),
        .init("Time", "Heure, RFC 868", "TCP 37", .clock),
        .init("Rdate", "Heure à distance, rdate", "TCP 37", .clock),

        .init("Syslog", "Journaux envoyés par d’autres", "TCP, UDP 514", .watching),
        .init("SNMP", "Surveillance SNMP", "UDP 161, 162, TCP 161", .watching),
        .init("Munin", "Surveillance Munin", "TCP 4949", .watching),

        .init("Printer", "Impression LPD", "TCP 515", .printing),
        .init("Jetdirect", "Imprimantes HP Jetdirect", "TCP 9100", .printing),
        .init("SANE", "Scanners en réseau", "TCP 6566", .printing),

        .init("Distcc", "Compilation répartie", "TCP 3632", .other),
    ]
}

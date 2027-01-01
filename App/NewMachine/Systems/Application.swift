import Foundation

/// Something ready to use as soon as its machine starts, mostly made by TurnKey Linux.
nonisolated struct Application: Hashable, Sendable {
    let name: String
    let use: Use
    /// What it is for, in a few words. `nil` for one that nobody here knows.
    let purpose: String?
    /// In MiB.
    let memory: Int

    init(_ name: String, _ use: Use, _ purpose: String?, memory: Int = 1024) {
        (self.name, self.use, self.purpose, self.memory) = (name, use, purpose, memory)
    }

    enum Use: CaseIterable, Sendable {
        case files, network, sites, wikis, talks, code, databases, projects, business, shops, learning, other

        var title: String {
            switch self {
            case .files: "Fichiers et médias"
            case .network: "Réseau et sécurité"
            case .sites: "Sites et blogs"
            case .wikis: "Wikis et documents"
            case .talks: "Discussion"
            case .code: "Développement"
            case .databases: "Bases de données"
            case .projects: "Projets et suivi"
            case .business: "Gestion"
            case .shops: "Boutiques"
            case .learning: "Formation"
            case .other: "Autres"
            }
        }

        var symbol: String {
            switch self {
            case .files: "folder"
            case .network: "network"
            case .sites: "globe"
            case .wikis: "book"
            case .talks: "bubble.left.and.bubble.right"
            case .code: "chevron.left.forwardslash.chevron.right"
            case .databases: "cylinder.split.1x2"
            case .projects: "checklist"
            case .business: "briefcase"
            case .shops: "cart"
            case .learning: "graduationcap"
            case .other: "shippingbox"
            }
        }
    }
}

nonisolated extension Application {
    /// `debian-13-turnkey-snipe-it_19.1.1-1_amd64.tar.zst`, `turnkey-snipe-it-18.1-bookworm-amd64.iso`. `nil` for a plain system.
    init?(file: String) {
        guard let match = file.firstMatch(of: /(?:^|-)turnkey-([a-z0-9]+(?:-[a-z][a-z0-9]*)*)/) else { return nil }
        let key = String(match.1)
        self = Self.known[key] ?? Application(key.split(separator: "-").map(\.capitalized).joined(separator: " "), .other, nil)
    }

    static let mailGateway = Application("Proxmox Mail Gateway", .network, "Filtre le courrier : spam et virus", memory: 4096)

    private static let known: [String: Application] = [
        "avideo": .init("AVideo", .files, "Plateforme de vidéos"),
        "fileserver": .init("File Server", .files, "Dossiers partagés sur le réseau, SMB et NFS"),
        "gallery": .init("Gallery", .files, "Albums de photos"),
        "mediaserver": .init("MediaServer", .files, "Films et musique, avec Jellyfin", memory: 2048),
        "nextcloud": .init("Nextcloud", .files, "Fichiers, agenda et contacts"),
        "owncloud": .init("ownCloud", .files, "Fichiers partagés et synchronisés"),
        "syncthing": .init("Syncthing", .files, "Dossiers synchronisés entre appareils"),
        "torrentserver": .init("Torrent Server", .files, "Téléchargement de torrents"),
        "zoneminder": .init("ZoneMinder", .files, "Vidéosurveillance"),

        "domain-controller": .init("Domain Controller", .network, "Domaine Active Directory, avec Samba"),
        "observium": .init("Observium", .network, "Surveillance des appareils du réseau"),
        "openldap": .init("OpenLDAP", .network, "Annuaire de comptes"),
        "openvpn": .init("OpenVPN", .network, "VPN"),
        "wireguard": .init("WireGuard", .network, "VPN"),

        "b2evolution": .init("b2evolution", .sites, "Blogs à plusieurs"),
        "concrete-cms": .init("Concrete CMS", .sites, "Site modifié directement dans la page"),
        "concrete5": .init("Concrete5", .sites, "L’ancien nom de Concrete CMS"),
        "drupal7": .init("Drupal 7", .sites, "Site web"),
        "drupal8": .init("Drupal 8", .sites, "Site web"),
        "drupal9": .init("Drupal 9", .sites, "Site web"),
        "drupal10": .init("Drupal 10", .sites, "Site web"),
        "drupal11": .init("Drupal 11", .sites, "Site web"),
        "e107": .init("e107", .sites, "Site et communauté"),
        "ezplatform": .init("eZ Platform", .sites, "Site d’entreprise, devenu Ibexa"),
        "ghost": .init("Ghost", .sites, "Blog et lettre d’information"),
        "ibexa": .init("Ibexa DXP", .sites, "Site d’entreprise", memory: 2048),
        "joomla3": .init("Joomla 3", .sites, "Site web"),
        "joomla4": .init("Joomla 4", .sites, "Site web"),
        "omeka": .init("Omeka", .sites, "Collections et expositions en ligne"),
        "plone": .init("Plone", .sites, "Site et intranet"),
        "processwire": .init("ProcessWire", .sites, "Site sur mesure"),
        "silverstripe": .init("SilverStripe", .sites, "Site sur mesure"),
        "typo3": .init("TYPO3", .sites, "Site d’entreprise"),
        "wordpress": .init("WordPress", .sites, "Site ou blog"),
        "xoops": .init("XOOPS", .sites, "Portail et communauté"),

        "bookstack": .init("BookStack", .wikis, "Wiki rangé en livres et en chapitres"),
        "dokuwiki": .init("DokuWiki", .wikis, "Wiki sans base de données"),
        "etherpad": .init("Etherpad", .wikis, "Texte écrit à plusieurs en même temps"),
        "foswiki": .init("Foswiki", .wikis, "Wiki d’entreprise"),
        "mayan-edms": .init("Mayan EDMS", .wikis, "Archives de documents", memory: 4096),
        "mediawiki": .init("MediaWiki", .wikis, "Le wiki de Wikipédia"),
        "moinmoin": .init("MoinMoin", .wikis, "Wiki"),

        "chatwoot": .init("Chatwoot", .talks, "Messagerie avec les clients", memory: 4096),
        "discourse": .init("Discourse", .talks, "Forum", memory: 2048),
        "elgg": .init("Elgg", .talks, "Réseau social privé"),
        "gnusocial": .init("GNU social", .talks, "Micro-blog décentralisé"),
        "mattermost": .init("Mattermost", .talks, "Messagerie d’équipe, comme Slack", memory: 2048),
        "mibew": .init("Mibew", .talks, "Discussion avec les visiteurs d’un site"),
        "mumble": .init("Mumble", .talks, "Discussion vocale"),
        "phpbb": .init("phpBB", .talks, "Forum"),
        "simplemachines": .init("SimpleMachines", .talks, "Forum"),
        "vanilla": .init("Vanilla", .talks, "Forum"),

        "ansible": .init("Ansible", .code, "Réglage de serveurs à distance"),
        "asp-net-core": .init("ASP.NET Core", .code, "Applications web en C#"),
        "cakephp": .init("CakePHP", .code, "Applications web en PHP"),
        "codeigniter": .init("CodeIgniter", .code, "Applications web en PHP"),
        "core": .init("TurnKey Core", .code, "Debian et les outils de TurnKey, sans rien de plus"),
        "django": .init("Django", .code, "Applications web en Python"),
        "gitea": .init("Gitea", .code, "Dépôts Git"),
        "gitlab": .init("GitLab", .code, "Dépôts Git, tickets et intégration continue", memory: 4096),
        "jenkins": .init("Jenkins", .code, "Intégration continue", memory: 2048),
        "lamp": .init("LAMP", .code, "Apache, MySQL et PHP"),
        "lapp": .init("LAPP", .code, "Apache, PostgreSQL et PHP"),
        "laravel": .init("Laravel", .code, "Applications web en PHP"),
        "lighttpd-php-fastcgi": .init("Lighttpd", .code, "Lighttpd, MySQL et PHP"),
        "nginx-php-fastcgi": .init("Nginx", .code, "Nginx, MySQL et PHP"),
        "nodejs": .init("Node.js", .code, "Applications web en JavaScript"),
        "rails": .init("Ruby on Rails", .code, "Applications web en Ruby"),
        "revision-control": .init("Revision Control", .code, "Dépôts Git, Subversion et Mercurial"),
        "symfony": .init("Symfony", .code, "Applications web en PHP"),
        "tkldev": .init("TKLDev", .code, "Fabrique d’images TurnKey"),
        "tomcat": .init("Tomcat", .code, "Applications web en Java"),
        "tomcat-apache": .init("Tomcat et Apache", .code, "Applications web en Java, derrière Apache"),
        "web2py": .init("web2py", .code, "Applications web en Python"),
        "yiiframework": .init("Yii", .code, "Applications web en PHP"),

        "couchdb": .init("CouchDB", .databases, "Documents JSON, par HTTP"),
        "mongodb": .init("MongoDB", .databases, "Documents JSON"),
        "mysql": .init("MySQL", .databases, "Base relationnelle, avec MariaDB"),
        "postgresql": .init("PostgreSQL", .databases, "Base relationnelle"),
        "redis": .init("Redis", .databases, "Clés et valeurs, en mémoire"),

        "bugzilla": .init("Bugzilla", .projects, "Suivi de bugs"),
        "collabtive": .init("Collabtive", .projects, "Projets d’équipe"),
        "faveo-helpdesk": .init("Faveo Helpdesk", .projects, "Demandes d’assistance"),
        "icescrum": .init("iceScrum", .projects, "Projets en Scrum"),
        "leantime": .init("Leantime", .projects, "Projets d’équipe"),
        "mantis": .init("Mantis", .projects, "Suivi de bugs"),
        "otrs": .init("OTRS", .projects, "Demandes d’assistance"),
        "redmine": .init("Redmine", .projects, "Projets, tickets et dépôts"),
        "roundup": .init("Roundup", .projects, "Suivi de tickets"),
        "trac": .init("Trac", .projects, "Tickets, wiki et dépôts"),
        "tracks": .init("Tracks", .projects, "Liste de choses à faire"),
        "znuny": .init("Znuny", .projects, "Demandes d’assistance, la suite d’OTRS"),

        "espocrm": .init("EspoCRM", .business, "Clients et ventes"),
        "foodsoft": .init("Foodsoft", .business, "Commandes d’un groupement d’achat"),
        "gameserver": .init("Game Server", .other, "Serveurs de jeux", memory: 2048),
        "invoice-ninja": .init("Invoice Ninja", .business, "Devis et factures"),
        "limesurvey": .init("LimeSurvey", .business, "Sondages et questionnaires"),
        "listmonk": .init("listmonk", .business, "Lettres d’information"),
        "matomo": .init("Matomo", .business, "Mesure d’audience d’un site"),
        "odoo": .init("Odoo", .business, "Ventes, stocks, comptabilité", memory: 2048),
        "orangehrm": .init("OrangeHRM", .business, "Ressources humaines"),
        "phplist": .init("phpList", .business, "Lettres d’information"),
        "processmaker": .init("ProcessMaker", .business, "Circuits de validation"),
        "sahana-eden": .init("Sahana Eden", .business, "Gestion de crises humanitaires"),
        "snipe-it": .init("Snipe-IT", .business, "Inventaire du matériel"),
        "suitecrm": .init("SuiteCRM", .business, "Clients et ventes"),
        "ushahidi": .init("Ushahidi", .business, "Témoignages récoltés sur une carte"),

        "bagisto": .init("Bagisto", .shops, "Boutique en ligne, avec Laravel"),
        "magento": .init("Magento", .shops, "Grande boutique en ligne", memory: 2048),
        "opencart": .init("OpenCart", .shops, "Boutique en ligne"),
        "oscommerce": .init("osCommerce", .shops, "Boutique en ligne"),
        "prestashop": .init("PrestaShop", .shops, "Boutique en ligne"),
        "zencart": .init("Zen Cart", .shops, "Boutique en ligne"),

        "canvas": .init("Canvas LMS", .learning, "Cours en ligne", memory: 4096),
        "mahara": .init("Mahara", .learning, "Portfolios d’élèves"),
        "moodle": .init("Moodle", .learning, "Cours en ligne"),
    ]
}

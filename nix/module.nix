{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.apctl;

  version = (builtins.fromTOML (builtins.readFile ../crates/controller/Cargo.toml)).package.version;

  # ../. is this repository. It is passed as a path, not a derivation, so the package's store
  # path is the one CI builds from the flake's `self` and pushes to the cache.
  apctl = pkgs.callPackage ./apctl.nix {
    src = ../.;
    inherit version;
  };

  portOf = address: lib.toInt (lib.last (lib.splitString ":" address));

  args =
    [
      "serve"
      "--data-dir"
      cfg.dataDir
      "--listen"
      cfg.listen
      "--emulate-version"
      cfg.emulateVersion
    ]
    ++ (
      if cfg.active then
        [
          "--active"
          "--inform-listen"
          cfg.informListen
          "--stun-listen"
          cfg.stunListen
          "--syslog-listen"
          cfg.syslogListen
        ]
      else
        [ "--active=false" ]
    )
    ++ lib.optionals (cfg.informUrl != null) [
      "--inform-url"
      cfg.informUrl
    ]
    ++ lib.optionals (cfg.keysFile != null) [
      "--keys"
      (toString cfg.keysFile)
    ]
    ++ lib.optionals (cfg.usersFile != null) [
      "--users-file"
      (toString cfg.usersFile)
    ]
    ++ lib.optionals (cfg.ouiFile != null) [
      "--oui-file"
      (toString cfg.ouiFile)
    ]
    ++ lib.optionals (cfg.backupKeyFile != null) [
      "--backup-key"
      (toString cfg.backupKeyFile)
    ];
in
{
  options.services.apctl = {
    enable = lib.mkEnableOption "apctl, a controller for UniFi access points";

    package = lib.mkOption {
      type = lib.types.package;
      default = apctl;
      defaultText = lib.literalExpression "apctl, this repository's package";
    };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/apctl";
      description = "State: config.db, metrics.db and logs.db.";
    };

    active = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Answer the APs' informs and push config. Off for the first start: only the web UI
        comes up, which holds the setup code and the import of an existing site.
      '';
    };

    listen = lib.mkOption {
      type = lib.types.str;
      default = "0.0.0.0:8090";
      description = "Web UI and API address.";
    };

    informListen = lib.mkOption {
      type = lib.types.str;
      default = "0.0.0.0:8080";
      description = "Where the APs' informs are received (active mode).";
    };

    stunListen = lib.mkOption {
      type = lib.types.str;
      default = "0.0.0.0:3478";
      description = "STUN listener the APs are pointed at (active mode).";
    };

    syslogListen = lib.mkOption {
      type = lib.types.str;
      default = "0.0.0.0:5514";
      description = "UDP address for the APs' syslog (active mode).";
    };

    informUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "http://10.22.22.10:8080/inform";
      description = ''
        Address APs adopted over SSH are told to inform to. Only needed for that path: a
        managed AP keeps the inform URL already in its record.
      '';
    };

    keysFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        `informdump import` snapshot, or a MAC-to-key JSON map. Shadow mode reads informs with
        it; active mode only uses it for an AP whose record has no key of its own.
      '';
    };

    usersFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        `username:argon2-hash` lines from `apctl hash-password`. Without it apctl keeps its own
        account, created in the web UI with the setup code printed at start.
      '';
    };

    ouiFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "IEEE OUI csv, for manufacturer names in the client list. Optional.";
    };

    backupKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        File holding the 64-hex-character backup key. Without it apctl writes backups
        unencrypted, and says so at start.
      '';
    };

    emulateVersion = lib.mkOption {
      type = lib.types.str;
      default = "10.6.106";
      description = ''
        Controller version to render into the AP configs. Set it to the version of the
        controller being replaced, so the shadow-mode dry run compares like with like.
      '';
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Open the UI port, and the inform/STUN/syslog ports when active.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.groups.apctl = { };
    users.users.apctl = {
      isSystemUser = true;
      group = "apctl";
      home = cfg.dataDir;
    };

    systemd.tmpfiles.rules = [ "d ${cfg.dataDir} 0750 apctl apctl -" ];

    networking.firewall = lib.mkIf cfg.openFirewall {
      allowedTCPPorts = [ (portOf cfg.listen) ] ++ lib.optional cfg.active (portOf cfg.informListen);
      allowedUDPPorts = lib.optionals cfg.active [
        (portOf cfg.syslogListen)
        (portOf cfg.stunListen)
      ];
    };

    systemd.services.apctl = {
      description = "apctl, controller for UniFi access points";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];

      serviceConfig = {
        User = "apctl";
        Group = "apctl";
        ExecStart = "${cfg.package}/bin/apctl " + lib.concatStringsSep " " args;
        # apctl exits itself to apply a restore (75) or when its engine stops (70); both
        # expect a restart rather than a tombstone.
        Restart = "always";
        RestartSec = 3;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        NoNewPrivileges = true;
        ReadWritePaths = [ cfg.dataDir ];
      };
    };
  };
}

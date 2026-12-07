# Transward

Transward is secure, auditable file transfer between an organization and its
external vendors: "Every transfer witnessed." It manages the scheduled and
event-driven SFTP exchanges an organization runs with its vendors, and keeps
exactly what happened in every one.

What it does:

- Endpoint and vendor management, with credential and key references rather
  than secrets scattered through configuration.
- Transfer jobs with retry and timeout policies, duplicate and overlap
  prevention, atomic delivery, verification, and recovery after a service or
  machine interruption. Every run ends clearly successful, failed,
  interrupted or uncertain.
- Complete transcripts: a readable timeline of each run beside the raw
  protocol evidence, with secrets redacted, kept as permanent evidence.
- Host keys as managed data: first contact needs trust to be established,
  and a changed vendor host key is blocked, never silently accepted.
- Per-vendor SSH compatibility policies, so one legacy vendor does not
  weaken every other connection; obsolete algorithms are never enabled
  automatically.
- A connection inspector for diagnosing a vendor's SSH setup.
- Automation without its own scheduler: jobs are invoked by OpCon and similar
  schedulers, cron or systemd timers, the CLI, the web button, or a
  file-arrival watch. MCP is the first interface; REST remains where plain
  HTTP is needed.
- Monitoring of disk space and of everything that expires (keys, host keys,
  PGP keys, overrides, the licence), notifications, audit history, and
  security monitoring of the OpenSSH and OpenSSL releases it depends on.
- Optional encryption at rest with one key per vendor, and PGP wherever files
  are sent or received.

How it is built and deployed: Transward implements the SSH and SFTP
protocols itself in gBASIC, with the cryptographic primitives bound from
OpenSSL, and keeps OpenSSH as a compatible fallback engine. Jobs export as
OpenSSH scripts, so a customer is never locked in. The production deployment
is a server inside the network (web interface, MCP, single sign-on, database,
key vault) and an edge in the DMZ that talks to vendors; the server connects
out to the edge, and the edge holds nothing readable. A small site can run
on one machine, and the web interface defaults to localhost. An
active/standby server pair is supported. Nothing phones home.

Platforms: Linux on x86-64 and on IBM Z (s390x), and Windows on x86-64;
packaged as .deb, .rpm and a tarball, and as MSI and MSIX on Windows.

Access: single sign-on through the customer's identity provider, with access
scoped to the vendors a person is assigned, so one department does not see
another's vendors.

Pricing is published, per band of enabled endpoints, yearly:

- Free: 3 endpoints, $0, the full engine, AI help in exchange for
  diagnostics.
- Standard: 25 endpoints, $2,500, human support by email next business day.
- Professional: 100 endpoints, $6,000, adds SSO, vendor scoping, the HA
  standby and faster response.
- Enterprise: unlimited, from $12,000, adds a FIPS mode, a source escrow
  option and a named contact.

The edge and the standby node are not charged. The licence is verified
offline, constrains configuration only, and never stops a running transfer.
Support uses the transcripts: a customer can send a diagnostics bundle,
optionally pseudonymized, and security decisions always go to a person.

Maturity: the first revision is built and working; the second revision (the
native engine, high availability, SSO and the server/edge split) is being
built now. Licences are sold through the WorkSplicer, Inc. customer portal.

What it is not: it does not implement SCP, has no internal scheduler, is not
a general-purpose workflow engine, and does not try to replicate every
feature of the large commercial managed file transfer suites.

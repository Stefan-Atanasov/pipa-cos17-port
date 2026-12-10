# Screen attention hotfix (v12.1, BUGS 298)
Root module (KernelSU / SukiSU) for testers on v12.1 until the next update. Build: `sh build.sh` -> out zip.
Binds the fixed PipaFrameworkOverlay (step dk values) only while the ROM still has the v12.1 overlay
(md5 1528f841...), so it turns itself off after the update. Install, restart, turn on Display > Screen attention.

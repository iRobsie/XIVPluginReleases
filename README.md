# XIVPluginReleases

This repository distributes DCRecovery and SyncStaller. Add this URL in Dalamud under Settings → Experimental → Custom Plugin Repositories.

    https://raw.githubusercontent.com/iRobsie/XIVPluginReleases/refs/heads/main/repo.json

## Publishing a DCRecovery update

Build DCRecovery using its local Release configuration, then run the publisher from this checkout:

    pwsh -NoProfile -File ./Publish-Plugins.ps1

The publisher uses DCRecoveryDev/Build/DCRecovery/DCRecovery/latest.zip next to this checkout. It uses the iRobsie credential from Git Credential Manager, uploads a versioned ZIP to GitHub Releases, and pushes repo.json after GitHub serves the asset. Increase the assembly version when package contents change.

## SyncStaller

SyncStaller is based on [ProximitySync by Kupli](https://github.com/KupliXIV/ProximitySync) and maintained by Celbell ([iRobsie](https://github.com/iRobsie)). Each release includes an installer ZIP and its corresponding AGPL source, license, and build instructions. [SyncStaller 0.0.4.3](https://github.com/iRobsie/XIVPluginReleases/releases/tag/SyncStaller-0.0.4.3)

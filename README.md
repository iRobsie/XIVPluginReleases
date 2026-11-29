# XIVPluginReleases

This repository distributes DCRecovery. Add this URL in Dalamud under Settings → Experimental → Custom Plugin Repositories.

    https://raw.githubusercontent.com/iRobsie/XIVPluginReleases/refs/heads/main/repo.json

## Publishing an update

Build DCRecovery using its local Release configuration, then run the publisher from this checkout:

    pwsh -NoProfile -File ./Publish-Plugins.ps1

The publisher uses DCRecoveryDev/Build/DCRecovery/DCRecovery/latest.zip next to this checkout. It uses the iRobsie credential from Git Credential Manager, uploads a versioned ZIP to GitHub Releases, and pushes repo.json after GitHub serves the asset. Increase the assembly version when package contents change.

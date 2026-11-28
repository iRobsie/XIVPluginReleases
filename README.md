# XIVPluginReleases

Add this URL in Dalamud under Settings → Experimental → Custom Plugin Repositories.

    https://raw.githubusercontent.com/iRobsie/XIVPluginReleases/main/repo.json

## Publishing an update

Build DCRecovery and Hair Effects using their local Release configurations.
From this checkout, run the publisher with PowerShell 7:

    pwsh -NoProfile -File ./Publish-Plugins.ps1

The publisher uses the DCRecovery package at DCRecoveryDev/Build/DCRecovery/DCRecovery/latest.zip
and packages the assemblies and plugin manifests from HairEffects/src/bin/Release.
Both paths are relative to the directory containing this checkout.
It uses the iRobsie credential from Git Credential Manager, uploads versioned ZIPs
to GitHub Releases, and pushes repo.json after GitHub serves both assets.
Increase the assembly and manifest versions when the package contents change.

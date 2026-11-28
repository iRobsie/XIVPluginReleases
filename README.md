# XIVPluginReleases

Add this URL in Dalamud under Settings → Experimental → Custom Plugin Repositories.

    https://raw.githubusercontent.com/iRobsie/XIVPluginReleases/main/repo.json

## Publishing an update

1. Upload the compiled ZIP to a GitHub Release tagged with the plugin's internal name and assembly version, such as DCRecovery-1.4.0.14.
2. Update that plugin's assembly version and both download URLs in epo.json to match the release asset. Use the API level from the ZIP manifest.
3. Commit the index update and run git push from this checkout.

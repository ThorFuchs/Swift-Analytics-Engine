# SwiftPM identity migration

The historical URL was `https://github.com/ThorFuchs/Swift-Calculation.git`
with product package label `Swift-Calculation`. Replace both together. Use
`https://github.com/ThorFuchs/Swift-Analytics-Engine.git` and the URL identity
`swift-analytics-engine` for both products. Keep the two existing imports.
Use the full tested revision from the [migration issue](https://github.com/ThorFuchs/Swift-Analytics-Engine/issues/23)
or a subsequently verified revision. For example, this pin exercises the
pre-migration implementation at the new location.

```swift
.package(url: "https://github.com/ThorFuchs/Swift-Analytics-Engine.git",
         revision: "f604bd6bc2d51d14454e271fae1fae330576de0b")
// In the target dependencies
.product(name: "Calculation", package: "swift-analytics-engine"),
.product(name: "CalculationTool", package: "swift-analytics-engine")
```

The root package is named `Swift-Analytics-Engine`. Analysis, Consumer
(including its test target) and Tool use its explicit local name and
`../..` so they can test uncommitted changes in any checkout directory.
A local path identity can reflect the directory name. Never combine that
path dependency with the URL. Neither the core nor these local packages
need pins. Probe's separate lock contains only Swift-JSON and Swift-Pivot.
The Swift workflow uses a relative checkout. No CI slug or example import
needs replacement. Deployment targets, product names, operation identifiers
and v1 contracts stay unchanged.

## Reproduce and recover

Run from a published checkout. Each invocation prints a new client directory
under `.build`. The [script](../Verification/Identity/check.sh) copies the
unaltered v1 example sources, disables HTTP redirects and the dependency
cache for resolution, generates the lock with SwiftPM and checks the graph,
revision, origin and both executables under forced resolution.

```sh
bash Verification/Identity/check.sh f604bd6bc2d51d14454e271fae1fae330576de0b
bash Verification/Identity/check.sh "$(git rev-parse HEAD)"
```

Set `before` and `candidate` to the respective directories. Restore both
files together, even when only the revision changed. Run the same check
again with the candidate's saved pair to return to the new revision.

```sh
cp "$before"/saved/Package.swift "$before"/saved/Package.resolved "$candidate/"
swift run --package-path "$candidate" --force-resolved-versions Consumer
head -n 1 Verification/Tool/requests.jsonl | swift run --package-path "$candidate" --force-resolved-versions ToolExample
cmp "$before/saved/Package.resolved" "$candidate/Package.resolved"
```

In a consuming application, save the tested pair in source control. After
changing the manifest run `swift package resolve`, inspect `Package.resolved`
and `swift package show-dependencies --format json`, then build with
`--force-resolved-versions`. Do not edit pins by hand or restore a URL
that depends on a redirect.

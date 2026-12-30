#!/bin/bash
# Run from the repository root with a published full commit ID.
set -euo pipefail
[[ ${1:-} =~ ^[0-9a-f]{40}$ ]] || exit 2
mkdir -p .build
client=$(mktemp -d .build/identity.XXXXXXXX)
echo "$client"
mkdir "$client/Sources"
cp -R Verification/Consumer/Sources/Consumer Verification/Tool/Sources/ToolExample "$client/Sources/"
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.followRedirects GIT_CONFIG_VALUE_0=false
cat > "$client/Package.swift" <<EOF
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "IdentityCheck",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [.package(url: "https://github.com/ThorFuchs/Swift-Analytics-Engine.git", revision: "$1")],
    targets: ["Consumer", "ToolExample"].map {
        .executableTarget(name: \$0, dependencies: [
            .product(name: "Calculation", package: "swift-analytics-engine"),
            .product(name: "CalculationTool", package: "swift-analytics-engine")
        ])
    }
)
EOF
swift package --package-path "$client" --disable-dependency-cache resolve
mkdir "$client/saved"
cp "$client"/Package.{swift,resolved} "$client/saved/"
swift package --package-path "$client" --force-resolved-versions show-dependencies --format json > "$client/graph.json"
python3 - "$client" "$1" <<'PY'
import json, pathlib, sys
root = pathlib.Path(sys.argv[1])
pin, = json.loads((root / "Package.resolved").read_text())["pins"]
node, = json.loads((root / "graph.json").read_text())["dependencies"]
assert pin["identity"] == node["identity"] == "swift-analytics-engine"
assert pin["location"] == node["url"] == "https://github.com/ThorFuchs/Swift-Analytics-Engine.git"
assert pin["kind"] == "remoteSourceControl" and pin["state"] == {"revision": sys.argv[2]}
assert node["dependencies"] == []
print(node["name"], pin)
PY
swift run --package-path "$client" --force-resolved-versions Consumer
head -n 1 Verification/Tool/requests.jsonl | swift run --package-path "$client" --force-resolved-versions ToolExample > "$client/result.json"
python3 - "$client/result.json" <<'PY'
import json, sys
r = json.load(open(sys.argv[1]))
assert r["version"] == 1 and r["tool"] == "comparison" and r["ok"]
values = [m["value"] for m in r["analysis"]["results"]]
assert values == ["2500.00", "25.00", "55.56"]
print(values)
PY
cmp "$client"/{saved/,}Package.resolved

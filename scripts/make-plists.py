#!/usr/bin/env python3
"""Writes the app and extension Info.plist files from Config/types.tsv.

usage: make-plists.py <types.tsv> <name> <bundle id> <version> <min macOS> <app plist> <extension plist>
"""
import plistlib
import sys

types_path, name, bundle_id, version, min_os, app_out, ext_out = sys.argv[1:8]

claimed, declared = [], []
for line in open(types_path, encoding="utf-8"):
    line = line.rstrip("\n")
    if not line or line.startswith("#"):
        continue
    identifier, kind, extensions, conforms_to = line.split("\t")
    extensions = extensions.split(",")
    claimed.append(identifier)
    if kind in ("import", "own"):
        declared.append({
            "UTTypeIdentifier": identifier,
            "UTTypeDescription": extensions[0].upper() + " file",
            "UTTypeConformsTo": conforms_to.split(","),
            "UTTypeTagSpecification": {"public.filename-extension": extensions},
        })

common = {
    "CFBundleDevelopmentRegion": "en",
    "CFBundleInfoDictionaryVersion": "6.0",
    "CFBundleShortVersionString": version,
    "CFBundleVersion": version,
    "CFBundleSupportedPlatforms": ["MacOSX"],
    "LSMinimumSystemVersion": min_os,
}

app = dict(common, **{
    "CFBundleName": name,
    "CFBundleDisplayName": name,
    "CFBundleExecutable": name,
    "CFBundleIdentifier": bundle_id,
    "CFBundlePackageType": "APPL",
    "NSPrincipalClass": "NSApplication",
    "NSHighResolutionCapable": True,
    "LSApplicationCategoryType": "public.app-category.developer-tools",
    "UTImportedTypeDeclarations": declared,
})

extension = dict(common, **{
    "CFBundleName": name + " Preview",
    "CFBundleDisplayName": name,
    "CFBundleExecutable": name + "Preview",
    "CFBundleIdentifier": bundle_id + ".preview",
    "CFBundlePackageType": "XPC!",
    "NSExtension": {
        "NSExtensionPointIdentifier": "com.apple.quicklook.preview",
        "NSExtensionPrincipalClass": "PreviewViewController",
        "NSExtensionAttributes": {
            "QLIsDataBasedPreview": False,
            "QLSupportsSearchableItems": False,
            "QLSupportedContentTypes": claimed,
        },
    },
})

for path, content in ((app_out, app), (ext_out, extension)):
    with open(path, "wb") as f:
        plistlib.dump(content, f)

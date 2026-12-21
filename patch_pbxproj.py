import re

pbx_path = "Drive Up.xcodeproj/project.pbxproj"
with open(pbx_path, "r") as f:
    pbx_data = f.read()

if "Assets.xcassets" in pbx_data:
    print("Assets.xcassets already in project!")

else:
    # 1. Create unique 24-character hex IDs
    file_ref_id = "A1B2C3D4E5F6789012345678"
    build_file_id = "B1C2D3E4F5A6789012345678"
    
    # 2. Add PBXBuildFile
    build_file_section = "/* Begin PBXBuildFile section */\n"
    pbx_data = pbx_data.replace(build_file_section, build_file_section + f"\t\t{build_file_id} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {file_ref_id} /* Assets.xcassets */; }};\n")
    
    # 3. Add PBXFileReference
    file_ref_section = "/* Begin PBXFileReference section */\n"
    pbx_data = pbx_data.replace(file_ref_section, file_ref_section + f"\t\t{file_ref_id} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = \"<group>\"; }};\n")
    
    # 4. Add to Main Group
    # Find the main group by looking at children
    # We'll just look for AppDelegate.swift's group and insert there
    group_match = re.search(r"(\w{24}) /\* \w+\.swift \*/,\n", pbx_data)
    if group_match:
        pbx_data = pbx_data.replace(group_match.group(0), f"\t\t\t\t{file_ref_id} /* Assets.xcassets */,\n\t\t\t\t{group_match.group(0)}")
        
    # 5. Add to PBXResourcesBuildPhase
    resources_phase = "/* Begin PBXResourcesBuildPhase section */"
    if resources_phase in pbx_data:
        # find files = (
        res_match = re.search(r"/\* Begin PBXResourcesBuildPhase section \*/.*?files = \(\n", pbx_data, re.DOTALL)
        if res_match:
            pbx_data = pbx_data.replace(res_match.group(0), res_match.group(0) + f"\t\t\t\t{build_file_id} /* Assets.xcassets in Resources */,\n")
    
    # 6. Set ASSETCATALOG_COMPILER_APPICON_NAME
    pbx_data = pbx_data.replace("buildSettings = {", "buildSettings = {\n\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;")

    with open(pbx_path, "w") as f:
        f.write(pbx_data)
    print("Patched project.pbxproj successfully!")


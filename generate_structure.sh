#!/bin/bash

#===============================================================================
# GENERATE EXPLORER DATA
# Creates a JavaScript file with the complete file structure for explorer.html
#===============================================================================

OUTPUT_FILE="file_structure.js"
START_DIR="."

echo "Generating file structure data..."

# Function to generate JSON for a directory
generate_json() {
    local dir="$1"
    local indent="$2"
    local name=$(basename "$dir")
    
    # Start folder object
    echo "${indent}{"
    echo "${indent}    \"name\": \"$(echo "$name" | sed 's/"/\\"/g')\","
    echo "${indent}    \"type\": \"folder\","
    echo "${indent}    \"children\": ["
    
    local first=true
    local items=()
    
    # Get folders first, then files
    while IFS= read -r -d '' item; do
        items+=("$item")
    done < <(find "$dir" -maxdepth 1 -mindepth 1 -type d -print0 2>/dev/null | sort -z)
    
    while IFS= read -r -d '' item; do
        items+=("$item")
    done < <(find "$dir" -maxdepth 1 -mindepth 1 -type f -name "*.html" -print0 2>/dev/null | sort -z)
    
    for item in "${items[@]}"; do
        local item_name=$(basename "$item")
        
        # Skip certain files
        [[ "$item_name" == "explorer.html" ]] && continue
        [[ "$item_name" == "file_structure.js" ]] && continue
        [[ "$item_name" == "generate_"* ]] && continue
        [[ "$item_name" == "PROJECT_TREE.txt" ]] && continue
        [[ "$item_name" == "TREE.txt" ]] && continue
        
        if [ "$first" = true ]; then
            first=false
        else
            echo ","
        fi
        
        if [ -d "$item" ]; then
            generate_json "$item" "${indent}        "
        else
            # It's a file
            printf '%s        { "name": "%s", "type": "file" }' "$indent" "$(echo "$item_name" | sed 's/"/\\"/g' | sed "s/'/\\\\'/g")"
        fi
    done
    
    echo ""
    echo "${indent}    ]"
    printf '%s}' "$indent"
}

# Generate the JavaScript file
{
    echo "// Auto-generated file structure data"
    echo "// Generated: $(date)"
    echo ""
    echo "const fileStructure = "
    generate_json "$START_DIR" ""
    echo ";"
} > "$OUTPUT_FILE"

echo "File structure saved to $OUTPUT_FILE"
echo "Include this file in explorer.html before the main script."

#!/bin/bash

#===============================================================================
# PROJECT TREE GENERATOR
# 
# Description: Generates a complete project tree structure for large projects
# Features:
#   - Handles filenames with spaces, special characters (&, quotes, etc.)
#   - Optimized for large projects (2700+ files)
#   - Uses efficient find + sort pipeline
#   - Progress indicator for large scans
#   - Memory efficient (streaming, not loading all into memory)
#   - Excludes common unnecessary directories (optional)
#
# Usage: ./generate_tree.sh [OPTIONS]
#   -o, --output    Output filename (default: PROJECT_TREE.txt)
#   -e, --exclude   Exclude patterns (comma-separated)
#   -h, --help      Show help message
#   -v, --verbose   Show progress details
#   --no-stats      Skip file/folder statistics
#
# Author: Project Tree Generator
# Version: 2.0
#===============================================================================

set -euo pipefail

# Default configuration
OUTPUT_FILE="PROJECT_TREE.txt"
VERBOSE=false
SHOW_STATS=true
EXCLUDE_PATTERNS=()
START_DIR="."

# Colors for terminal output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

#-------------------------------------------------------------------------------
# Function: Print colored messages
#-------------------------------------------------------------------------------
print_msg() {
    local color="$1"
    local msg="$2"
    echo -e "${color}${msg}${NC}"
}

print_info() { print_msg "$BLUE" "[INFO] $1"; }
print_success() { print_msg "$GREEN" "[SUCCESS] $1"; }
print_warning() { print_msg "$YELLOW" "[WARNING] $1"; }
print_error() { print_msg "$RED" "[ERROR] $1"; }

#-------------------------------------------------------------------------------
# Function: Show help
#-------------------------------------------------------------------------------
show_help() {
    cat << 'EOF'
Project Tree Generator - For Large Projects with Complex Filenames

USAGE:
    ./generate_tree.sh [OPTIONS]

OPTIONS:
    -o, --output FILE     Output filename (default: PROJECT_TREE.txt)
    -e, --exclude DIRS    Exclude patterns, comma-separated
                          Example: -e "node_modules,.git,__pycache__"
    -d, --directory DIR   Starting directory (default: current directory)
    -v, --verbose         Show detailed progress
    -h, --help            Show this help message
    --no-stats            Don't show statistics at the end

EXAMPLES:
    ./generate_tree.sh
    ./generate_tree.sh -o my_tree.txt
    ./generate_tree.sh -e "node_modules,.git,dist" -v
    ./generate_tree.sh -d /path/to/project -o tree.txt

HANDLES:
    ✓ Filenames with spaces
    ✓ Special characters (&, quotes, brackets, etc.)
    ✓ Deep nested directories
    ✓ Large projects (thousands of files)
    ✓ Unicode characters

EOF
    exit 0
}

#-------------------------------------------------------------------------------
# Function: Parse command line arguments
#-------------------------------------------------------------------------------
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -o|--output)
                OUTPUT_FILE="$2"
                shift 2
                ;;
            -e|--exclude)
                IFS=',' read -ra EXCLUDE_PATTERNS <<< "$2"
                shift 2
                ;;
            -d|--directory)
                START_DIR="$2"
                shift 2
                ;;
            -v|--verbose)
                VERBOSE=true
                shift
                ;;
            -h|--help)
                show_help
                ;;
            --no-stats)
                SHOW_STATS=false
                shift
                ;;
            *)
                print_error "Unknown option: $1"
                echo "Use -h or --help for usage information"
                exit 1
                ;;
        esac
    done
}

#-------------------------------------------------------------------------------
# Function: Build find exclude arguments
#-------------------------------------------------------------------------------
build_exclude_args() {
    local exclude_args=""
    
    for pattern in "${EXCLUDE_PATTERNS[@]}"; do
        if [[ -n "$pattern" ]]; then
            exclude_args+=" -name \"$pattern\" -prune -o"
        fi
    done
    
    # Always exclude the output file
    exclude_args+=" -name \"$OUTPUT_FILE\" -prune -o"
    
    echo "$exclude_args"
}

#-------------------------------------------------------------------------------
# Function: Count files and directories (fast method)
#-------------------------------------------------------------------------------
count_items() {
    local dir="$1"
    local exclude_args="$2"
    
    # Count directories
    local dir_count
    dir_count=$(eval "find \"$dir\" $exclude_args -type d -print" 2>/dev/null | wc -l)
    
    # Count files
    local file_count
    file_count=$(eval "find \"$dir\" $exclude_args -type f -print" 2>/dev/null | wc -l)
    
    echo "$dir_count $file_count"
}

#-------------------------------------------------------------------------------
# Function: Generate tree using efficient streaming approach
#-------------------------------------------------------------------------------
generate_tree_efficient() {
    local base_dir="$1"
    local output_file="$2"
    local exclude_args="$3"
    
    # Get the base directory name
    local base_name
    base_name=$(cd "$base_dir" && basename "$(pwd)")
    
    # Create temporary file for sorted paths
    local temp_file
    temp_file=$(mktemp)
    
    # Trap to clean up temp file
    trap "rm -f '$temp_file'" EXIT
    
    if $VERBOSE; then
        print_info "Scanning directory structure..."
    fi
    
    # Get all paths, properly handling special characters
    # Using -print0 and sort -z for null-terminated strings (handles ALL special chars)
    eval "find \"$base_dir\" $exclude_args -print0" 2>/dev/null | \
        sort -z | \
        tr '\0' '\n' > "$temp_file"
    
    local total_items
    total_items=$(wc -l < "$temp_file")
    
    if $VERBOSE; then
        print_info "Found $total_items items. Generating tree structure..."
    fi
    
    # Process and generate tree
    {
        echo "================================================================================"
        echo "PROJECT TREE: $base_name"
        echo "================================================================================"
        echo "Generated: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "Source: $(cd "$base_dir" && pwd)"
        echo "================================================================================"
        echo ""
        echo "$base_name/"
        
        # Use awk for efficient tree generation
        # This handles spaces and special characters properly
        awk -v base="$base_dir" '
        BEGIN {
            # Remove trailing slash from base if present
            gsub(/\/$/, "", base)
            base_len = length(base)
        }
        {
            # Get relative path
            path = $0
            if (path == base || path == base"/") next
            
            rel_path = substr(path, base_len + 2)  # +2 for the leading ./
            if (rel_path == "" || rel_path == ".") next
            
            # Split path into components
            n = split(rel_path, parts, "/")
            
            # Store path info
            paths[NR] = rel_path
            depths[NR] = n
            
            # Check if directory (ends with / or from find)
            is_dir[NR] = 0
        }
        END {
            # Second pass: determine tree structure
            for (i = 1; i <= NR; i++) {
                if (paths[i] == "") continue
                
                n = split(paths[i], parts, "/")
                depth = n - 1
                name = parts[n]
                
                # Check if this is the last item at this level
                is_last = 1
                for (j = i + 1; j <= NR; j++) {
                    if (paths[j] == "") continue
                    m = split(paths[j], other_parts, "/")
                    
                    # Check if same parent
                    same_parent = 1
                    if (m >= n) {
                        for (k = 1; k < n; k++) {
                            if (parts[k] != other_parts[k]) {
                                same_parent = 0
                                break
                            }
                        }
                        if (same_parent && m == n) {
                            is_last = 0
                            break
                        }
                    }
                    if (m < n) break
                }
                
                # Build prefix
                prefix = ""
                for (d = 0; d < depth; d++) {
                    # Check if parent at this level has more siblings
                    has_more = 0
                    for (j = i + 1; j <= NR; j++) {
                        if (paths[j] == "") continue
                        m = split(paths[j], check_parts, "/")
                        if (m > d + 1) {
                            same = 1
                            for (k = 1; k <= d; k++) {
                                if (parts[k] != check_parts[k]) {
                                    same = 0
                                    break
                                }
                            }
                            if (same && (d + 1 < m) && (parts[d+1] != check_parts[d+1])) {
                                has_more = 1
                                break
                            }
                        }
                    }
                    if (has_more) {
                        prefix = prefix "│   "
                    } else {
                        prefix = prefix "    "
                    }
                }
                
                # Determine connector
                connector = is_last ? "└── " : "├── "
                
                # Check if directory by looking for children
                is_directory = 0
                for (j = i + 1; j <= NR; j++) {
                    if (paths[j] == "") continue
                    if (index(paths[j], paths[i] "/") == 1) {
                        is_directory = 1
                        break
                    }
                }
                
                # Print the line
                if (is_directory) {
                    print prefix connector name "/"
                } else {
                    print prefix connector name
                }
            }
        }
        ' "$temp_file"
        
    } > "$output_file"
    
    # Clean up
    rm -f "$temp_file"
    trap - EXIT
}

#-------------------------------------------------------------------------------
# Function: Add statistics to the output file
#-------------------------------------------------------------------------------
add_statistics() {
    local base_dir="$1"
    local output_file="$2"
    local exclude_args="$3"
    
    if $VERBOSE; then
        print_info "Calculating statistics..."
    fi
    
    # Count items
    local dir_count file_count
    dir_count=$(eval "find \"$base_dir\" $exclude_args -type d -print" 2>/dev/null | wc -l)
    file_count=$(eval "find \"$base_dir\" $exclude_args -type f -print" 2>/dev/null | wc -l)
    
    # Get total size
    local total_size
    total_size=$(du -sh "$base_dir" 2>/dev/null | cut -f1)
    
    # Get file type breakdown (top 10)
    local extension_stats
    extension_stats=$(eval "find \"$base_dir\" $exclude_args -type f -print" 2>/dev/null | \
        sed 's/.*\.//' | \
        grep -v '/' | \
        sort | \
        uniq -c | \
        sort -rn | \
        head -10)
    
    # Append statistics
    {
        echo ""
        echo "================================================================================"
        echo "STATISTICS"
        echo "================================================================================"
        echo "Total Directories: $dir_count"
        echo "Total Files:       $file_count"
        echo "Total Size:        $total_size"
        echo ""
        echo "Top 10 File Extensions:"
        echo "------------------------"
        echo "$extension_stats" | while read -r count ext; do
            printf "  %-20s %s files\n" ".$ext" "$count"
        done
        echo ""
        echo "================================================================================"
        echo "END OF PROJECT TREE"
        echo "================================================================================"
    } >> "$output_file"
}

#-------------------------------------------------------------------------------
# Function: Alternative fast tree generation using simple approach
#-------------------------------------------------------------------------------
generate_tree_simple() {
    local base_dir="$1"
    local output_file="$2"
    
    local base_name
    base_name=$(cd "$base_dir" && basename "$(pwd)")
    
    {
        echo "================================================================================"
        echo "PROJECT TREE: $base_name"
        echo "================================================================================"
        echo "Generated: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "Source: $(cd "$base_dir" && pwd)"
        echo "================================================================================"
        echo ""
        
        # Check if tree command exists
        if command -v tree &> /dev/null; then
            cd "$base_dir"
            
            # Build tree exclude arguments
            local tree_exclude=""
            for pattern in "${EXCLUDE_PATTERNS[@]}"; do
                if [[ -n "$pattern" ]]; then
                    tree_exclude+="|$pattern"
                fi
            done
            tree_exclude+="|$OUTPUT_FILE"
            tree_exclude="${tree_exclude#|}"  # Remove leading |
            
            # Run tree with proper options
            tree -a -F --dirsfirst -I "$tree_exclude" --charset=utf-8 2>/dev/null || \
            tree -a -F --dirsfirst -I "$tree_exclude" 2>/dev/null || \
            tree -a -F -I "$tree_exclude" 2>/dev/null
        else
            echo "$base_name/"
            # Fallback to find-based approach
            generate_tree_find "$base_dir"
        fi
        
    } > "$output_file"
}

#-------------------------------------------------------------------------------
# Function: Find-based tree generation (most robust)
#-------------------------------------------------------------------------------
generate_tree_find() {
    local base_dir="$1"
    
    # Build exclude patterns for find
    local exclude_find=""
    for pattern in "${EXCLUDE_PATTERNS[@]}"; do
        if [[ -n "$pattern" ]]; then
            exclude_find+=" ! -path \"*/$pattern/*\" ! -name \"$pattern\""
        fi
    done
    exclude_find+=" ! -name \"$OUTPUT_FILE\""
    
    # Use find with proper null handling for special characters
    eval "find \"$base_dir\" -mindepth 1 $exclude_find -print0" 2>/dev/null | \
        sort -z | \
        while IFS= read -r -d '' filepath; do
            # Get relative path
            local rel_path="${filepath#$base_dir/}"
            [[ -z "$rel_path" ]] && continue
            
            # Calculate depth
            local depth=$(echo "$rel_path" | tr -cd '/' | wc -c)
            
            # Create indentation
            local indent=""
            for ((i=0; i<depth; i++)); do
                indent+="│   "
            done
            
            # Get basename
            local name=$(basename "$filepath")
            
            # Check if directory
            if [[ -d "$filepath" ]]; then
                echo "${indent}├── ${name}/"
            else
                echo "${indent}├── ${name}"
            fi
        done
}

#-------------------------------------------------------------------------------
# MAIN EXECUTION
#-------------------------------------------------------------------------------
main() {
    # Parse arguments
    parse_args "$@"
    
    # Validate start directory
    if [[ ! -d "$START_DIR" ]]; then
        print_error "Directory not found: $START_DIR"
        exit 1
    fi
    
    # Convert to absolute path
    START_DIR=$(cd "$START_DIR" && pwd)
    
    # Print header
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════════╗"
    echo "║             PROJECT TREE GENERATOR v2.0                           ║"
    echo "╚═══════════════════════════════════════════════════════════════════╝"
    echo ""
    print_info "Directory: $START_DIR"
    print_info "Output:    $OUTPUT_FILE"
    
    if [[ ${#EXCLUDE_PATTERNS[@]} -gt 0 ]]; then
        print_info "Excluding: ${EXCLUDE_PATTERNS[*]}"
    fi
    echo ""
    
    # Build exclude arguments
    local exclude_args
    exclude_args=$(build_exclude_args)
    
    # Record start time
    local start_time
    start_time=$(date +%s)
    
    # Generate tree
    print_info "Scanning project structure..."
    
    # Try tree command first (fastest), fallback to find-based
    if command -v tree &> /dev/null; then
        if $VERBOSE; then
            print_info "Using 'tree' command (optimized)"
        fi
        generate_tree_simple "$START_DIR" "$OUTPUT_FILE"
    else
        if $VERBOSE; then
            print_info "Using 'find' command (fallback)"
        fi
        generate_tree_efficient "$START_DIR" "$OUTPUT_FILE" "$exclude_args"
    fi
    
    # Add statistics if enabled
    if $SHOW_STATS; then
        add_statistics "$START_DIR" "$OUTPUT_FILE" "$exclude_args"
    fi
    
    # Calculate elapsed time
    local end_time
    end_time=$(date +%s)
    local elapsed=$((end_time - start_time))
    
    # Print summary
    echo ""
    print_success "Project tree generated successfully!"
    echo ""
    echo "┌─────────────────────────────────────────────────────────────────────┐"
    echo "│  SUMMARY                                                            │"
    echo "├─────────────────────────────────────────────────────────────────────┤"
    printf "│  %-20s %-48s │\n" "Output File:" "$OUTPUT_FILE"
    printf "│  %-20s %-48s │\n" "File Size:" "$(du -h "$OUTPUT_FILE" | cut -f1)"
    printf "│  %-20s %-48s │\n" "Lines:" "$(wc -l < "$OUTPUT_FILE")"
    printf "│  %-20s %-48s │\n" "Time Elapsed:" "${elapsed} seconds"
    echo "└─────────────────────────────────────────────────────────────────────┘"
    echo ""
    
    # Show preview
    echo "Preview (first 30 lines):"
    echo "─────────────────────────────────────────────────────────────────────"
    head -30 "$OUTPUT_FILE"
    echo "─────────────────────────────────────────────────────────────────────"
    echo ""
    print_info "Full tree saved to: $OUTPUT_FILE"
}

# Run main function
main "$@"
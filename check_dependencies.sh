#!/bin/bash

# pwn-check
# This script checks pnpm-lock.yaml, package-lock.json, or yarn.lock files
# for specific dependency versions that may be vulnerable.
#
# Usage: ./check_dependencies.sh
# Run this script in a directory containing one of the supported lock files.
#
# Output:
# - GREEN: Safe version found (different from vulnerable version)
# - RED: Vulnerable version found (matches target version)
# - GRAY: Dependency not found in project

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
GRAY='\033[0;90m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Dependencies to check (package_name:version)
DEPENDENCIES=(
    "backslash:0.2.1"
    "chalk-template:1.1.1"
    "supports-hyperlinks:4.1.1"
    "has-ansi:6.0.1"
    "simple-swizzle:0.2.3"
    "color-string:2.1.1"
    "error-ex:1.3.3"
    "color-name:2.0.1"
    "is-arrayish:0.3.3"
    "slice-ansi:7.1.1"
    "color-convert:3.1.1"
    "wrap-ansi:9.0.1"
    "ansi-regex:6.2.1"
    "supports-color:10.2.1"
    "strip-ansi:7.1.1"
    "chalk:5.6.1"
    "debug:4.4.2"
    "ansi-styles:6.2.2"
    "axios:1.14.1"
    "axios:0.30.4"
    "plain-crypto-js:*"
)

# Function to check pnpm-lock.yaml
check_pnpm_lock() {
    local file="$1"
    echo -e "${YELLOW}Checking pnpm-lock.yaml...${NC}"
    
    for dep in "${DEPENDENCIES[@]}"; do
        IFS=':' read -r package target_version <<< "$dep"
        
        # Look for the package in pnpm-lock.yaml
        # pnpm stores dependencies in different ways, so we check multiple patterns
        found_version=""
        
        # Check in dependencies section
        if grep -q "^\s*$package:" "$file" 2>/dev/null; then
            found_version=$(grep "^\s*$package:" "$file" | head -1 | sed "s/.*$package: *\([^[:space:]]*\).*/\1/" | sed 's/[^0-9.]//g')
        fi
        
        # Also check in the packages section for the actual resolved version
        if [[ -z "$found_version" ]]; then
            # Look for /$package@ pattern in packages section
            packages_version=$(grep "^\s*/$package@" "$file" 2>/dev/null | head -1 | sed "s/.*\/$package@\([^:]*\):.*/\1/")
            if [[ -n "$packages_version" ]]; then
                found_version="$packages_version"
            fi
        fi
        
        if [[ -n "$found_version" ]]; then
            if [[ "$target_version" == "*" ]]; then
                echo -e "${RED}✗ $package: $found_version (any version is vulnerable)${NC}"
            elif [[ "$found_version" == "$target_version" ]]; then
                echo -e "${RED}✗ $package: $found_version (matches target version - potentially vulnerable)${NC}"
            else
                echo -e "${GREEN}✓ $package: $found_version (safe version)${NC}"
            fi
        else
            echo -e "${GRAY}○ $package: not found${NC}"
        fi
    done
}

# Function to check package-lock.json
check_package_lock() {
    local file="$1"
    echo -e "${YELLOW}Checking package-lock.json...${NC}"
    
    for dep in "${DEPENDENCIES[@]}"; do
        IFS=':' read -r package target_version <<< "$dep"
        
        # Use jq if available, otherwise use grep/sed
        found_version=""
        if command -v jq &> /dev/null; then
            found_version=$(jq -r ".dependencies.\"$package\".version // .packages.\"node_modules/$package\".version // empty" "$file" 2>/dev/null)
        else
            # Fallback to grep/sed parsing
            found_version=$(grep -A 3 "\"$package\":" "$file" 2>/dev/null | grep "\"version\":" | head -1 | sed 's/.*"version": *"\([^"]*\)".*/\1/')
        fi
        
        if [[ -n "$found_version" && "$found_version" != "null" ]]; then
            if [[ "$target_version" == "*" ]]; then
                echo -e "${RED}✗ $package: $found_version (any version is vulnerable)${NC}"
            elif [[ "$found_version" == "$target_version" ]]; then
                echo -e "${RED}✗ $package: $found_version (matches target version - potentially vulnerable)${NC}"
            else
                echo -e "${GREEN}✓ $package: $found_version (safe version)${NC}"
            fi
        else
            echo -e "${GRAY}○ $package: not found${NC}"
        fi
    done
}

# Function to check yarn.lock
check_yarn_lock() {
    local file="$1"
    echo -e "${YELLOW}Checking yarn.lock...${NC}"
    
    for dep in "${DEPENDENCIES[@]}"; do
        IFS=':' read -r package target_version <<< "$dep"
        
        # Look for the package in yarn.lock
        found_version=""
        
        # Yarn.lock format: "package-name@version", "package-name@^version", etc. (without quotes in the line start)
        # Look for version: line after the package name
        if grep -q "^$package@" "$file" 2>/dev/null; then
            # Get the version from the next few lines after finding the package
            found_version=$(grep -A 5 "^$package@" "$file" 2>/dev/null | grep "^  version" | head -1 | sed 's/.*version *"\([^"]*\)".*/\1/')
        fi
        
        if [[ -n "$found_version" ]]; then
            if [[ "$target_version" == "*" ]]; then
                echo -e "${RED}✗ $package: $found_version (any version is vulnerable)${NC}"
            elif [[ "$found_version" == "$target_version" ]]; then
                echo -e "${RED}✗ $package: $found_version (matches target version - potentially vulnerable)${NC}"
            else
                echo -e "${GREEN}✓ $package: $found_version (safe version)${NC}"
            fi
        else
            echo -e "${GRAY}○ $package: not found${NC}"
        fi
    done
}

# Show help
show_help() {
    echo "pwn-check"
    echo "================================"
    echo
    echo "This script checks for specific dependency versions that may be vulnerable."
    echo
    echo "Usage: $0 [OPTIONS]"
    echo
    echo "Options:"
    echo "  -h, --help    Show this help message"
    echo
    echo "The script will automatically detect and check:"
    echo "  • pnpm-lock.yaml"
    echo "  • package-lock.json" 
    echo "  • yarn.lock"
    echo
    echo "Color coding:"
    echo -e "  ${GREEN}Green${NC}: Safe version found (different from vulnerable version)"
    echo -e "  ${RED}Red${NC}: Vulnerable version found (matches target version)"
    echo -e "  ${GRAY}Gray${NC}: Dependency not found in project"
}

# Main logic
main() {
    # Check for help flag
    if [[ "$1" == "-h" || "$1" == "--help" ]]; then
        show_help
        exit 0
    fi
    
    echo -e "${YELLOW}pwn-check${NC}"
    echo "=================================="
    echo
    
    # Check which lock files exist
    lock_files_found=0
    
    if [[ -f "pnpm-lock.yaml" ]]; then
        check_pnpm_lock "pnpm-lock.yaml"
        lock_files_found=$((lock_files_found + 1))
        echo
    fi
    
    if [[ -f "package-lock.json" ]]; then
        check_package_lock "package-lock.json"
        lock_files_found=$((lock_files_found + 1))
        echo
    fi
    
    if [[ -f "yarn.lock" ]]; then
        check_yarn_lock "yarn.lock"
        lock_files_found=$((lock_files_found + 1))
        echo
    fi
    
    if [[ $lock_files_found -eq 0 ]]; then
        echo -e "${RED}No lock files found (pnpm-lock.yaml, package-lock.json, or yarn.lock)${NC}"
        echo "Please run this script in a directory containing a lock file."
        exit 1
    fi
    
    echo "=================================="
}

# Run the main function
main "$@"

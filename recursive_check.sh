#!/bin/bash

# Recursive pwn-check (Optimized Version)
# This script recursively finds lock files and runs check_dependencies.sh on each project
# with parallel processing for maximum performance
#
# Usage: ./recursive_check.sh [options] [directory]

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
GRAY='\033[0;90m'
NC='\033[0m' # No Color

# Default settings
DEFAULT_JOBS=4
JOBS=$DEFAULT_JOBS

# Get the directory where this script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK_SCRIPT="$SCRIPT_DIR/check_dependencies.sh"

# Arrays to track results
declare -a CLEAN_PROJECTS
declare -a VULNERABLE_PROJECTS  
declare -a FAILED_PROJECTS
# Array to track unique projects (to avoid duplicates)
declare -a UNIQUE_PROJECTS

# Function to show help
show_help() {
    echo "Recursive pwn-check"
    echo "=================================="
    echo
    echo "This script recursively finds lock files and runs dependency vulnerability checks"
    echo "with parallel processing for optimal performance."
    echo
    echo "Usage: $0 [options] [directory]"
    echo
    echo "Arguments:"
    echo "  directory         Directory to search recursively (default: current directory)"
    echo
    echo "Options:"
    echo "  -j, --jobs N      Number of parallel jobs (default: $DEFAULT_JOBS, max: 16)"
    echo "  -h, --help        Show this help message"
    echo "  --no-parallel     Disable parallel processing"
    echo
    echo "The script will find and check:"
    echo "  • pnpm-lock.yaml"
    echo "  • package-lock.json" 
    echo "  • yarn.lock"
    echo
    echo "Performance optimizations:"
    echo "  • Single optimized find command"
    echo "  • Parallel project processing"
    echo "  • Reduced subshell overhead"
    echo "  • Automatic concurrency control"
    echo
    echo "Note: node_modules directories are automatically excluded from the search."
}

# Function to check if check_dependencies.sh exists
check_script_exists() {
    if [[ ! -f "$CHECK_SCRIPT" ]]; then
        echo -e "${RED}Error: check_dependencies.sh not found at: $CHECK_SCRIPT${NC}"
        echo "Please make sure check_dependencies.sh is in the same directory as this script."
        exit 1
    fi
    
    if [[ ! -x "$CHECK_SCRIPT" ]]; then
        echo -e "${YELLOW}Making check_dependencies.sh executable...${NC}"
        chmod +x "$CHECK_SCRIPT"
    fi
}

# Function to check if project is already tracked
is_project_tracked() {
    local project_dir="$1"
    for tracked_project in "${UNIQUE_PROJECTS[@]}"; do
        if [[ "$tracked_project" == "$project_dir" ]]; then
            return 0
        fi
    done
    return 1
}

# Function to get project status (from arrays)
get_project_status() {
    local project_dir="$1"
    
    for project in "${FAILED_PROJECTS[@]}"; do
        if [[ "$project" == "$project_dir" ]]; then
            echo "FAILED"
            return
        fi
    done
    
    for project in "${VULNERABLE_PROJECTS[@]}"; do
        if [[ "$project" == "$project_dir" ]]; then
            echo "VULNERABLE" 
            return
        fi
    done
    
    for project in "${CLEAN_PROJECTS[@]}"; do
        if [[ "$project" == "$project_dir" ]]; then
            echo "CLEAN"
            return
        fi
    done
    
    echo ""
}

# Function to update project status (avoiding duplicates and prioritizing severity)
update_project_status() {
    local project_dir="$1"
    local new_status="$2"
    
    local current_status=$(get_project_status "$project_dir")
    
    # Remove project from current category
    if [[ -n "$current_status" ]]; then
        case "$current_status" in
            "CLEAN")
                # Remove from CLEAN_PROJECTS array
                for i in "${!CLEAN_PROJECTS[@]}"; do
                    if [[ "${CLEAN_PROJECTS[$i]}" == "$project_dir" ]]; then
                        unset 'CLEAN_PROJECTS[$i]'
                        break
                    fi
                done
                ;;
            "VULNERABLE")
                # Remove from VULNERABLE_PROJECTS array  
                for i in "${!VULNERABLE_PROJECTS[@]}"; do
                    if [[ "${VULNERABLE_PROJECTS[$i]}" == "$project_dir" ]]; then
                        unset 'VULNERABLE_PROJECTS[$i]'
                        break
                    fi
                done
                ;;
            "FAILED")
                # Remove from FAILED_PROJECTS array
                for i in "${!FAILED_PROJECTS[@]}"; do
                    if [[ "${FAILED_PROJECTS[$i]}" == "$project_dir" ]]; then
                        unset 'FAILED_PROJECTS[$i]'
                        break
                    fi
                done
                ;;
        esac
    fi
    
    # Determine final status based on priority: FAILED > VULNERABLE > CLEAN
    local final_status="$new_status"
    if [[ -n "$current_status" ]]; then
        case "$current_status" in
            "FAILED")
                final_status="FAILED"
                ;;
            "VULNERABLE")
                if [[ "$new_status" != "FAILED" ]]; then
                    final_status="VULNERABLE"
                fi
                ;;
        esac
    fi
    
    # Add to appropriate array
    case "$final_status" in
        "CLEAN")
            CLEAN_PROJECTS+=("$project_dir")
            ;;
        "VULNERABLE")
            VULNERABLE_PROJECTS+=("$project_dir")
            ;;
        "FAILED")
            FAILED_PROJECTS+=("$project_dir")
            ;;
    esac
    
    # Track as unique project
    if ! is_project_tracked "$project_dir"; then
        UNIQUE_PROJECTS+=("$project_dir")
    fi
}

# Function to analyze vulnerability status from check output
analyze_vulnerability_status() {
    local output="$1"
    
    # Check if output contains vulnerable indicators (RED ✗ markers)
    if echo "$output" | grep -q "✗.*matches target version - potentially vulnerable"; then
        echo "VULNERABLE"
    elif echo "$output" | grep -q -E "(✓|○)"; then
        # Contains only safe (✓) or not found (○) indicators
        echo "CLEAN"
    else
        # No recognizable vulnerability check output
        echo "UNKNOWN"
    fi
}

# Function to run check on a project directory (optimized for parallel execution)
check_project_parallel() {
    local project_dir="$1"
    local lock_file="$2"
    local job_id="$3"
    local main_pid="${4:-$$}"
    
    
    # Create temporary files for this job
    local output_file="/tmp/pwn_check_${main_pid}_$job_id.out"
    local error_file="/tmp/pwn_check_${main_pid}_$job_id.err"
    
    
    local check_output
    local exit_code
    local status
    
    # Execute the check and capture output
    {
        echo
        echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        echo -e "${BLUE}📁 Checking project: ${YELLOW}$project_dir${NC}"
        echo -e "${BLUE}📄 Lock file: ${YELLOW}$(basename "$lock_file")${NC}"
        echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        echo
        
        # Run the check script and capture output
        check_output=$(cd "$project_dir" && "$CHECK_SCRIPT" 2>"$error_file")
        exit_code=$?
        
        # Display the output
        echo "$check_output"
        
        # Include any errors
        if [[ -s "$error_file" ]]; then
            echo -e "${RED}Errors encountered:${NC}"
            cat "$error_file"
        fi
        
    } > "$output_file" 2>&1
    
    
    # Analyze vulnerability status if check was successful
    if [[ $exit_code -eq 0 ]]; then
        status=$(analyze_vulnerability_status "$check_output")
    else
        status="FAILED"
    fi
    
    
    # Clean up error file
    rm -f "$error_file"
    
    # Write result to temp result file for parallel processing
    echo "$output_file:$project_dir:$exit_code:$status" > "/tmp/pwn_check_result_${main_pid}_$job_id"
}

# Function to process results from parallel jobs
process_job_results() {
    local result_line="$1"
    IFS=':' read -r output_file project_dir exit_code status <<< "$result_line"
    
    # Display the output
    if [[ -f "$output_file" ]]; then
        cat "$output_file"
        rm -f "$output_file"
    fi
    
    # Update project status (handles duplicates and priority)
    local final_status="$status"
    if [[ "$final_status" != "CLEAN" && "$final_status" != "VULNERABLE" ]]; then
        final_status="FAILED"
    fi
    update_project_status "$project_dir" "$final_status"
}

# Optimized function to find all lock files in a single command
find_lock_files() {
    local search_dir="$1"
    
    # Single find command with OR conditions for all file types
    # This is much faster than running find three times
    find "$search_dir" \( -name "pnpm-lock.yaml" -o -name "package-lock.json" -o -name "yarn.lock" \) -not -path "*/node_modules/*" -type f 2>/dev/null
}

# Main function
main() {
    local search_dir="."
    local parallel_mode=true
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            -h|--help)
                show_help
                exit 0
                ;;
            -j|--jobs)
                if [[ -n "$2" && "$2" =~ ^[0-9]+$ ]]; then
                    JOBS="$2"
                    if [[ $JOBS -gt 16 ]]; then
                        echo -e "${YELLOW}Warning: Maximum 16 jobs allowed, using 16${NC}"
                        JOBS=16
                    elif [[ $JOBS -lt 1 ]]; then
                        echo -e "${YELLOW}Warning: Minimum 1 job required, using 1${NC}"
                        JOBS=1
                    fi
                    shift 2
                else
                    echo -e "${RED}Error: --jobs requires a number${NC}"
                    exit 1
                fi
                ;;
            --no-parallel)
                parallel_mode=false
                JOBS=1
                shift
                ;;
            -*)
                echo -e "${RED}Error: Unknown option $1${NC}"
                show_help
                exit 1
                ;;
            *)
                search_dir="$1"
                shift
                ;;
        esac
    done
    
    # Verify the search directory exists
    if [[ ! -d "$search_dir" ]]; then
        echo -e "${RED}Error: Directory '$search_dir' does not exist.${NC}"
        exit 1
    fi
    
    # Check if check_dependencies.sh exists
    check_script_exists
    
    # Convert to absolute path
    search_dir="$(cd "$search_dir" && pwd)"
    
    echo -e "${YELLOW}Recursive pwn-check${NC}"
    echo "=================================="
    echo -e "${BLUE}Searching in: ${YELLOW}$search_dir${NC}"
    echo -e "${BLUE}Excluding: ${YELLOW}node_modules directories${NC}"
    if [[ "$parallel_mode" == "true" ]]; then
        echo -e "${BLUE}Parallel jobs: ${YELLOW}$JOBS${NC}"
    else
        echo -e "${BLUE}Mode: ${YELLOW}Sequential${NC}"
    fi
    echo
    
    echo -e "${MAGENTA}🔍 Scanning for lock files...${NC}"
    
    # Use optimized find function
    local start_time=$(date +%s)
    local -a lock_files=()
    while IFS= read -r file; do
        lock_files+=("$file")
    done < <(find_lock_files "$search_dir")
    local find_time=$(($(date +%s) - start_time))
    
    # Check if any lock files were found
    if [[ ${#lock_files[@]} -eq 0 ]]; then
        echo -e "${RED}No lock files found in $search_dir${NC}"
        echo "Searched for: pnpm-lock.yaml, package-lock.json, yarn.lock"
        echo "(Excluding node_modules directories)"
        exit 1
    fi
    
    echo -e "${GREEN}Found ${#lock_files[@]} lock file(s) to check ${YELLOW}(${find_time}s)${NC}"
    echo
    
    # Process lock files
    local total_start_time=$(date +%s)
    
    if [[ "$parallel_mode" == "true" && ${#lock_files[@]} -gt 1 ]]; then
        echo -e "${MAGENTA}🚀 Processing projects in parallel...${NC}"
        
        # Parallel processing using background jobs
        local -a job_pids=()
        local job_id=0
        
        for lock_file in "${lock_files[@]}"; do
            local project_dir="$(dirname "$lock_file")"
            
            # Wait if we've reached the job limit
            if [[ ${#job_pids[@]} -ge $JOBS ]]; then
                # Wait for the first job to complete
                local first_pid=${job_pids[0]}
                wait "$first_pid"
                # Remove the completed job from the array
                job_pids=("${job_pids[@]:1}")
            fi
            
            # Start background job - let check_project_parallel handle its own output and result files
            check_project_parallel "$project_dir" "$lock_file" "$job_id" "$$" &
            local bg_pid=$!
            job_pids+=("$bg_pid")
            
            job_id=$((job_id + 1))
        done
        
        # Wait for all remaining jobs to complete
        echo -e "${MAGENTA}⏳ Waiting for remaining jobs to complete...${NC}"
        for pid in "${job_pids[@]}"; do
            wait "$pid"
        done
        
        # Collect and process all results
        local -a all_results=()
        for ((i=0; i<job_id; i++)); do
            local temp_result_file="/tmp/pwn_check_result_$$_$i"
            if [[ -f "$temp_result_file" ]]; then
                all_results+=("$(cat "$temp_result_file")")
                rm -f "$temp_result_file"
            fi
        done
        
        # Process all results
        for result in "${all_results[@]}"; do
            process_job_results "$result"
        done
        
    else
        # Sequential processing (fallback or single file)
        echo -e "${MAGENTA}📋 Processing projects sequentially...${NC}"
        
        for lock_file in "${lock_files[@]}"; do
            local project_dir="$(dirname "$lock_file")"
            
            echo
            echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
            echo -e "${BLUE}📁 Checking project: ${YELLOW}$project_dir${NC}"
            echo -e "${BLUE}📄 Lock file: ${YELLOW}$(basename "$lock_file")${NC}"
            echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
            echo
            
            # Run check and capture output
            local check_output
            local exit_code
            check_output=$(cd "$project_dir" && "$CHECK_SCRIPT" 2>&1)
            exit_code=$?
            
            # Display the output
            echo "$check_output"
            
            # Analyze and categorize result
            if [[ $exit_code -eq 0 ]]; then
                local status=$(analyze_vulnerability_status "$check_output")
                local final_status="$status"
                if [[ "$final_status" != "CLEAN" && "$final_status" != "VULNERABLE" ]]; then
                    final_status="FAILED"
                fi
                update_project_status "$project_dir" "$final_status"
            else
                update_project_status "$project_dir" "FAILED"
            fi
        done
    fi
    
    local total_time=$(($(date +%s) - total_start_time))
    
    # Compact arrays to remove any gaps from unset operations
    CLEAN_PROJECTS=("${CLEAN_PROJECTS[@]}")
    VULNERABLE_PROJECTS=("${VULNERABLE_PROJECTS[@]}")
    FAILED_PROJECTS=("${FAILED_PROJECTS[@]}")
    
    # Sort arrays for consistent output
    if [[ ${#CLEAN_PROJECTS[@]} -gt 0 ]]; then
        IFS=$'\n' CLEAN_PROJECTS=($(printf '%s\n' "${CLEAN_PROJECTS[@]}" | sort))
    fi
    if [[ ${#VULNERABLE_PROJECTS[@]} -gt 0 ]]; then
        IFS=$'\n' VULNERABLE_PROJECTS=($(printf '%s\n' "${VULNERABLE_PROJECTS[@]}" | sort))
    fi
    if [[ ${#FAILED_PROJECTS[@]} -gt 0 ]]; then
        IFS=$'\n' FAILED_PROJECTS=($(printf '%s\n' "${FAILED_PROJECTS[@]}" | sort))
    fi
    
    # Summary
    echo
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${YELLOW}Scan Summary${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}📊 Total projects scanned: ${#UNIQUE_PROJECTS[@]}${NC}"
    echo -e "${GREEN}✅ Clean projects (no vulnerabilities): ${#CLEAN_PROJECTS[@]}${NC}"
    echo -e "${RED}⚠️  Vulnerable projects: ${#VULNERABLE_PROJECTS[@]}${NC}"
    echo -e "${GRAY}❌ Failed to check: ${#FAILED_PROJECTS[@]}${NC}"
    
    # Show clean projects
    if [[ ${#CLEAN_PROJECTS[@]} -gt 0 ]]; then
        echo
        echo -e "${GREEN}Clean Projects:${NC}"
        for project in "${CLEAN_PROJECTS[@]}"; do
            echo -e "  ${GREEN}✓${NC} $project"
        done
    fi
    
    # Show vulnerable projects
    if [[ ${#VULNERABLE_PROJECTS[@]} -gt 0 ]]; then
        echo
        echo -e "${RED}Vulnerable Projects:${NC}"
        for project in "${VULNERABLE_PROJECTS[@]}"; do
            echo -e "  ${RED}⚠${NC} $project"
        done
    fi
    
    # Show failed projects
    if [[ ${#FAILED_PROJECTS[@]} -gt 0 ]]; then
        echo
        echo -e "${GRAY}Failed Projects:${NC}"
        for project in "${FAILED_PROJECTS[@]}"; do
            echo -e "  ${GRAY}✗${NC} $project"
        done
    fi
    
    echo
    echo -e "${BLUE}⏱️  Total scan time: ${total_time}s${NC}"
    if [[ "$parallel_mode" == "true" && ${#lock_files[@]} -gt 1 ]]; then
        echo -e "${BLUE}🚀 Processed with $JOBS parallel jobs${NC}"
    fi
    echo
    echo -e "${CYAN}Legend: ${GREEN}Green${NC} = Safe, ${RED}Red${NC} = Vulnerable, ${GRAY}Gray${NC} = Not Found${NC}"
    echo
    
    # Cleanup any remaining temp files
    rm -f /tmp/pwn_check_$$_*.out /tmp/pwn_check_$$_*.err /tmp/pwn_check_result_$$_* 2>/dev/null
}

# Cleanup function for signal handling
cleanup() {
    echo -e "\n${YELLOW}Cleaning up...${NC}"
    # Kill any remaining background jobs
    jobs -p | xargs -r kill 2>/dev/null
    # Remove temp files
    rm -f /tmp/pwn_check_$$_*.out /tmp/pwn_check_$$_*.err /tmp/pwn_check_result_$$_* 2>/dev/null
    exit 1
}

# Set up signal handlers
trap cleanup INT TERM

# Run the main function with all arguments
main "$@"

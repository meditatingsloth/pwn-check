# Test Cases for pwn-check

This directory contains test projects with example lock files to validate the pwn-check vulnerability scanner functionality.

## Test Project Structure

```
test/
├── safe-project/           # ✅ All dependencies are safe versions
├── vulnerable-project/     # ❌ Contains multiple vulnerable versions
├── mixed-project/          # ⚠️ Mix of safe and vulnerable versions
└── clean-project/          # ⚪ No target dependencies present
```

## Test Projects

### 1. 🟢 safe-project

Contains dependencies with **safe versions** (different from the target vulnerable versions).

**Expected Results:**

- All found dependencies should show as **GREEN** (safe versions)
- Dependencies: chalk, debug, supports-color, color-name, error-ex, etc.
- Example: `chalk: 4.1.2 (safe version)` instead of vulnerable `5.6.1`

### 2. 🔴 vulnerable-project

Contains multiple dependencies with **exact vulnerable versions** that match the target list.

**Vulnerable versions included:**

- `backslash: 0.2.1` ❌
- `chalk: 5.6.1` ❌
- `chalk-template: 1.1.1` ❌
- `debug: 4.4.2` ❌
- `supports-hyperlinks: 4.1.1` ❌
- `ansi-regex: 6.2.1` ❌
- `ansi-styles: 6.2.2` ❌
- `color-convert: 3.1.1` ❌
- `color-name: 2.0.1` ❌
- `color-string: 2.1.1` ❌
- `error-ex: 1.3.3` ❌
- `has-ansi: 6.0.1` ❌
- `is-arrayish: 0.3.3` ❌
- `simple-swizzle: 0.2.3` ❌
- `slice-ansi: 7.1.1` ❌
- `strip-ansi: 7.1.1` ❌
- `supports-color: 10.2.1` ❌
- `wrap-ansi: 9.0.1` ❌
- `axios: 1.14.1` ❌
- `plain-crypto-js: 1.0.0` ❌ (any version is vulnerable)

**Expected Results:**

- Multiple dependencies should show as **RED** (vulnerable versions)
- Each vulnerable dependency should display: `✗ package: version (matches target version - potentially vulnerable)`

### 3. ⚡ mixed-project

Contains a **combination** of safe and vulnerable versions to test mixed scenarios.

**Contains:**

- `chalk: 5.6.1` ❌ (vulnerable)
- `supports-hyperlinks: 4.1.1` ❌ (vulnerable)
- `slice-ansi: 7.1.1` ❌ (vulnerable)
- `ansi-styles: 6.2.2` ❌ (vulnerable)
- `color-string: 2.1.1` ❌ (vulnerable)
- `error-ex: 1.3.3` ❌ (vulnerable)
- `is-arrayish: 0.3.3` ❌ (vulnerable)
- `wrap-ansi: 9.0.1` ❌ (vulnerable)
- `axios: 0.30.4` ❌ (vulnerable)
- `plain-crypto-js: 2.0.0` ❌ (any version is vulnerable)
- But `debug: 4.3.4` ✅ (safe - not the vulnerable 4.4.2)
- And `supports-color: 8.1.1` ✅ (safe - not the vulnerable 10.2.1)

**Expected Results:**

- Mix of **RED** (vulnerable) and **GREEN** (safe) indicators
- Some dependencies will show as **GRAY** (not found)

### 4. ⚪ clean-project

Contains **none of the target dependencies** being checked for vulnerabilities.

**Dependencies included:**

- `express: 4.18.2`
- `lodash: 4.17.21`
- `moment: 2.29.4`

**Expected Results:**

- All target dependencies should show as **GRAY** (not found)
- Output should be: `○ package: not found` for all 21 target entries

## File Formats

Each test project contains all three supported lock file formats:

- 📄 `pnpm-lock.yaml` - pnpm lock file format
- 📄 `package-lock.json` - npm lock file format
- 📄 `yarn.lock` - Yarn lock file format

## Running Tests

### Test Individual Projects

```bash
# Test safe project
cd test/safe-project && ../../check_dependencies.sh

# Test vulnerable project
cd test/vulnerable-project && ../../check_dependencies.sh

# Test mixed project
cd test/mixed-project && ../../check_dependencies.sh

# Test clean project
cd test/clean-project && ../../check_dependencies.sh
```

### Test All Projects Recursively

```bash
# From the pwn-check root directory
./recursive_check.sh test/
```

## Expected Output Legend

- 🟢 **Green**: `✓ package: version (safe version)` - Dependency found with safe version
- 🔴 **Red**: `✗ package: version (matches target version - potentially vulnerable)` - Vulnerable version detected
- ⚫ **Gray**: `○ package: not found` - Dependency not present in project

## Target Vulnerable Versions

The scanner checks for these exact versions that were compromised:

| Package             | Vulnerable Version |
| ------------------- | ------------------ |
| backslash           | 0.2.1              |
| chalk-template      | 1.1.1              |
| supports-hyperlinks | 4.1.1              |
| has-ansi            | 6.0.1              |
| simple-swizzle      | 0.2.3              |
| color-string        | 2.1.1              |
| error-ex            | 1.3.3              |
| color-name          | 2.0.1              |
| is-arrayish         | 0.3.3              |
| slice-ansi          | 7.1.1              |
| color-convert       | 3.1.1              |
| wrap-ansi           | 9.0.1              |
| ansi-regex          | 6.2.1              |
| supports-color      | 10.2.1             |
| strip-ansi          | 7.1.1              |
| chalk               | 5.6.1              |
| debug               | 4.4.2              |
| ansi-styles         | 6.2.2              |
| axios               | 1.14.1             |
| axios               | 0.30.4             |
| plain-crypto-js     | * (any)            |

## Validation Checklist

When testing, verify:

- ✅ Safe project shows mostly GREEN results
- ✅ Vulnerable project shows multiple RED results
- ✅ Mixed project shows combination of RED/GREEN/GRAY
- ✅ Clean project shows all GRAY results
- ✅ All three lock file formats work correctly
- ✅ Recursive scanning finds all test projects
- ✅ Color coding is consistent and readable

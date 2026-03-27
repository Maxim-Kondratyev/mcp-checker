#!/bin/bash
# MCP Server Health & Discovery Checker for AWS TAM/SA
# Maintained by: maxmax
# Usage: ./check-mcps.sh [--auto-add] [--config-path /path/to/mcp.json]

set -euo pipefail

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Defaults
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REGISTRY_FILE="${SCRIPT_DIR}/mcp-registry.json"
CONFIG_PATH="${HOME}/.kiro/settings/mcp.json"
AUTO_ADD=false
UVX_PATH="$(which uvx 2>/dev/null || echo "${HOME}/.local/bin/uvx")"

# Parse args
while [[ $# -gt 0 ]]; do
  case $1 in
    --auto-add) AUTO_ADD=true; shift ;;
    --config-path) CONFIG_PATH="$2"; shift 2 ;;
    --registry) REGISTRY_FILE="$2"; shift 2 ;;
    -h|--help)
      echo "Usage: $(basename "$0") [--auto-add] [--config-path PATH] [--registry PATH]"
      echo ""
      echo "  --auto-add       Automatically add missing recommended servers (disabled by default)"
      echo "  --config-path    Path to mcp.json (default: ~/.kiro/settings/mcp.json)"
      echo "  --registry       Path to registry JSON (default: ./mcp-registry.json)"
      exit 0
      ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

# Check dependencies
if ! command -v jq &> /dev/null; then
  echo -e "${RED}Error: jq is required. Install with: brew install jq${NC}"
  exit 1
fi

if [[ ! -f "$REGISTRY_FILE" ]]; then
  echo -e "${RED}Error: Registry file not found at ${REGISTRY_FILE}${NC}"
  exit 1
fi

if [[ ! -f "$CONFIG_PATH" ]]; then
  echo -e "${RED}Error: MCP config not found at ${CONFIG_PATH}${NC}"
  exit 1
fi

echo -e "${CYAN}╔══════════════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║       MCP Server Check — $(date '+%Y-%m-%d %H:%M')          ║${NC}"
echo -e "${CYAN}╚══════════════════════════════════════════════════════╝${NC}"
echo ""

REGISTRY_DATE=$(jq -r '._meta.last_updated' "$REGISTRY_FILE")
echo -e "Registry last updated: ${BLUE}${REGISTRY_DATE}${NC}"
echo ""

# Count stats
INSTALLED=0
ACTIVE=0
DISABLED=0
MISSING_RECOMMENDED=0
NEW_AVAILABLE=0
DEPRECATED=0

# --- Check currently installed servers ---
echo -e "${CYAN}── Currently Installed ──${NC}"
for server in $(jq -r '.mcpServers | keys[]' "$CONFIG_PATH"); do
  is_disabled=$(jq -r ".mcpServers[\"$server\"].disabled // false" "$CONFIG_PATH")
  INSTALLED=$((INSTALLED + 1))

  # Check if it exists in registry
  in_registry=$(jq -r ".servers[\"$server\"] // empty" "$REGISTRY_FILE")
  registry_status=""
  if [[ -n "$in_registry" ]]; then
    registry_status=$(jq -r ".servers[\"$server\"].status" "$REGISTRY_FILE")
  fi

  if [[ "$is_disabled" == "true" ]]; then
    DISABLED=$((DISABLED + 1))
    echo -e "  ${YELLOW}⏸  ${server}${NC} (disabled)"
  else
    ACTIVE=$((ACTIVE + 1))
    if [[ "$registry_status" == "deprecated" ]]; then
      DEPRECATED=$((DEPRECATED + 1))
      echo -e "  ${RED}⚠  ${server}${NC} (active but DEPRECATED in registry)"
    else
      echo -e "  ${GREEN}✓  ${server}${NC}"
    fi
  fi
done

echo ""
echo -e "  Total: ${INSTALLED} installed (${GREEN}${ACTIVE} active${NC}, ${YELLOW}${DISABLED} disabled${NC})"
echo ""

# --- Check for deprecated servers ---
if [[ $DEPRECATED -gt 0 ]]; then
  echo -e "${RED}── Deprecated Servers (consider removing) ──${NC}"
  for server in $(jq -r '.mcpServers | keys[]' "$CONFIG_PATH"); do
    registry_status=$(jq -r ".servers[\"$server\"].status // \"unknown\"" "$REGISTRY_FILE")
    if [[ "$registry_status" == "deprecated" ]]; then
      desc=$(jq -r ".servers[\"$server\"].description // \"No description\"" "$REGISTRY_FILE")
      echo -e "  ${RED}✗  ${server}${NC} — ${desc}"
    fi
  done
  echo ""
fi

# --- Check for new/missing servers from registry ---
echo -e "${CYAN}── Available but Not Installed ──${NC}"
MISSING_LIST=""
for server in $(jq -r '.servers | keys[]' "$REGISTRY_FILE"); do
  status=$(jq -r ".servers[\"$server\"].status" "$REGISTRY_FILE")
  [[ "$status" == "deprecated" ]] && continue

  installed=$(jq -r ".mcpServers[\"$server\"] // empty" "$CONFIG_PATH")
  if [[ -z "$installed" ]]; then
    NEW_AVAILABLE=$((NEW_AVAILABLE + 1))
    recommended=$(jq -r ".servers[\"$server\"].recommended" "$REGISTRY_FILE")
    desc=$(jq -r ".servers[\"$server\"].description" "$REGISTRY_FILE")
    category=$(jq -r ".servers[\"$server\"].category" "$REGISTRY_FILE")

    if [[ "$recommended" == "true" ]]; then
      MISSING_RECOMMENDED=$((MISSING_RECOMMENDED + 1))
      echo -e "  ${GREEN}★  ${server}${NC} [${category}] — ${desc} ${GREEN}(recommended)${NC}"
      MISSING_LIST="${MISSING_LIST} ${server}"
    else
      echo -e "  ${BLUE}○  ${server}${NC} [${category}] — ${desc}"
    fi
  fi
done

if [[ $NEW_AVAILABLE -eq 0 ]]; then
  echo -e "  ${GREEN}All registry servers are already configured.${NC}"
fi
echo ""

# --- Auto-add missing recommended servers ---
if [[ "$AUTO_ADD" == "true" && $MISSING_RECOMMENDED -gt 0 ]]; then
  echo -e "${CYAN}── Auto-Adding Recommended Servers ──${NC}"

  # Create backup
  BACKUP="${CONFIG_PATH}.backup.$(date +%Y%m%d%H%M%S)"
  cp "$CONFIG_PATH" "$BACKUP"
  echo -e "  Backup saved to: ${BLUE}${BACKUP}${NC}"

  for server in $MISSING_LIST; do
    install_method=$(jq -r ".servers[\"$server\"].install_method" "$REGISTRY_FILE")
    package=$(jq -r ".servers[\"$server\"].package // empty" "$REGISTRY_FILE")

    if [[ "$install_method" == "uvx" && -n "$package" ]]; then
      # Add server entry to mcp.json (disabled by default for safety)
      TEMP=$(mktemp)
      jq --arg name "$server" --arg pkg "$package" --arg uvx "$UVX_PATH" \
        '.mcpServers[$name] = {
          "command": $uvx,
          "args": [$pkg],
          "env": {"FASTMCP_LOG_LEVEL": "ERROR"},
          "disabled": true
        }' "$CONFIG_PATH" > "$TEMP" && mv "$TEMP" "$CONFIG_PATH"
      echo -e "  ${GREEN}+  Added ${server}${NC} (disabled — enable manually when ready)"
    else
      echo -e "  ${YELLOW}⏭  Skipped ${server}${NC} (non-standard install method: ${install_method})"
    fi
  done
  echo ""
fi

# --- Summary ---
echo -e "${CYAN}── Summary ──${NC}"
echo -e "  Installed:              ${INSTALLED}"
echo -e "  Active:                 ${GREEN}${ACTIVE}${NC}"
echo -e "  Disabled:               ${YELLOW}${DISABLED}${NC}"
echo -e "  Deprecated:             ${RED}${DEPRECATED}${NC}"
echo -e "  New available:          ${BLUE}${NEW_AVAILABLE}${NC}"
echo -e "  Missing (recommended):  ${GREEN}${MISSING_RECOMMENDED}${NC}"
echo ""

if [[ $MISSING_RECOMMENDED -gt 0 && "$AUTO_ADD" == "false" ]]; then
  echo -e "${YELLOW}Tip: Run with --auto-add to automatically add missing recommended servers.${NC}"
fi

echo -e "${CYAN}Done.${NC}"

#!/usr/bin/env bash
# -------------------------------------------------------
# Home Media Server Stack — Directory Setup Script
# Creates the config and data directory structure,
# sets ownership, and generates a default .env file.
# -------------------------------------------------------
set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

print_header() {
    echo ""
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}  Home Media Server Stack — Setup${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
}

print_step() {
    echo -e "${GREEN}[✓]${NC} $1"
}

print_warn() {
    echo -e "${YELLOW}[!]${NC} $1"
}

print_error() {
    echo -e "${RED}[✗]${NC} $1"
}

# -----------------------------------------------------------
# Detect user/group IDs
# -----------------------------------------------------------
PUID=$(id -u)
PGID=$(id -g)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

print_header
echo -e "Detected UID: ${BOLD}${PUID}${NC}  GID: ${BOLD}${PGID}${NC}"
echo -e "Working directory: ${BOLD}${SCRIPT_DIR}${NC}"
echo ""

# -----------------------------------------------------------
# Load DATA_ROOT and CONFIG_ROOT from .env if it exists
# -----------------------------------------------------------
DATA_ROOT="./data"
CONFIG_ROOT="./config"

if [[ -f "${SCRIPT_DIR}/.env" ]]; then
    # Source only the variables we care about
    DATA_ROOT=$(grep -E '^DATA_ROOT=' "${SCRIPT_DIR}/.env" | cut -d'=' -f2- || echo "./data")
    CONFIG_ROOT=$(grep -E '^CONFIG_ROOT=' "${SCRIPT_DIR}/.env" | cut -d'=' -f2- || echo "./config")
    DATA_ROOT="${DATA_ROOT:-./data}"
    CONFIG_ROOT="${CONFIG_ROOT:-./config}"
fi

# Resolve relative paths against SCRIPT_DIR
if [[ "${DATA_ROOT}" == ./* ]]; then
    DATA_ROOT="${SCRIPT_DIR}/${DATA_ROOT#./}"
fi
if [[ "${CONFIG_ROOT}" == ./* ]]; then
    CONFIG_ROOT="${SCRIPT_DIR}/${CONFIG_ROOT#./}"
fi

echo -e "Data root:   ${BOLD}${DATA_ROOT}${NC}"
echo -e "Config root: ${BOLD}${CONFIG_ROOT}${NC}"
echo ""

# -----------------------------------------------------------
# Create config directories (one per service)
# -----------------------------------------------------------
echo -e "${BOLD}Creating config directories...${NC}"

CONFIG_DIRS=(
    "jellyfin"
    "radarr"
    "sonarr"
    "prowlarr"
    "bazarr"
    "jellyseerr"
    "qbittorrent"
)

for dir in "${CONFIG_DIRS[@]}"; do
    mkdir -p "${CONFIG_ROOT}/${dir}"
    print_step "${CONFIG_ROOT}/${dir}"
done

echo ""

# -----------------------------------------------------------
# Create data directories (TRaSH Guides structure)
# -----------------------------------------------------------
echo -e "${BOLD}Creating data directories (TRaSH Guides layout)...${NC}"

DATA_DIRS=(
    "torrents"
    "media/movies"
    "media/tv"
)

for dir in "${DATA_DIRS[@]}"; do
    mkdir -p "${DATA_ROOT}/${dir}"
    print_step "${DATA_ROOT}/${dir}"
done

echo ""

# -----------------------------------------------------------
# Set ownership
# -----------------------------------------------------------
echo -e "${BOLD}Setting ownership (${PUID}:${PGID})...${NC}"

chown -R "${PUID}:${PGID}" "${CONFIG_ROOT}" 2>/dev/null && \
    print_step "Config directories" || \
    print_warn "Could not chown config dirs (may need sudo)"

chown -R "${PUID}:${PGID}" "${DATA_ROOT}" 2>/dev/null && \
    print_step "Data directories" || \
    print_warn "Could not chown data dirs (may need sudo)"

echo ""

# -----------------------------------------------------------
# Generate .env file (only if it doesn't already exist)
# -----------------------------------------------------------
ENV_FILE="${SCRIPT_DIR}/.env"

if [[ ! -f "${ENV_FILE}" ]]; then
    echo -e "${BOLD}Generating .env file...${NC}"
    cat > "${ENV_FILE}" <<EOF
# -------------------------------------------------------
# Home Media Server Stack - Environment Configuration
# -------------------------------------------------------

# User/Group ID — detected automatically by setup.sh
PUID=${PUID}
PGID=${PGID}

# Timezone — https://en.wikipedia.org/wiki/List_of_tz_database_time_zones
TZ=Asia/Kolkata

# Root path for media and downloads (single mount for hardlinks/atomic moves).
# Change this to an absolute path if your media lives on a separate drive,
# e.g. /mnt/storage/data
DATA_ROOT=./data

# Root path for service configuration databases and settings.
CONFIG_ROOT=./config
EOF
    print_step ".env file created at ${ENV_FILE}"
else
    print_warn ".env already exists — not overwriting. Verify PUID/PGID are correct."
fi

echo ""

# -----------------------------------------------------------
# Verify Docker is available
# -----------------------------------------------------------
echo -e "${BOLD}Checking prerequisites...${NC}"

if command -v docker &>/dev/null; then
    DOCKER_VERSION=$(docker --version | head -1)
    print_step "Docker found: ${DOCKER_VERSION}"
else
    print_error "Docker is not installed or not in PATH"
    echo "  Install: https://docs.docker.com/engine/install/"
fi

if docker compose version &>/dev/null 2>&1; then
    COMPOSE_VERSION=$(docker compose version --short 2>/dev/null || echo "unknown")
    print_step "Docker Compose found: v${COMPOSE_VERSION}"
else
    print_error "Docker Compose (v2) is not available"
    echo "  It should be bundled with modern Docker Desktop/Engine."
fi

echo ""

# -----------------------------------------------------------
# Print summary
# -----------------------------------------------------------
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BOLD}  Setup Complete! Service Web UIs:${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
printf "  %-16s %s\n" "Jellyfin"     "http://localhost:8096"
printf "  %-16s %s\n" "Radarr"       "http://localhost:7878"
printf "  %-16s %s\n" "Sonarr"       "http://localhost:8989"
printf "  %-16s %s\n" "Prowlarr"     "http://localhost:9696"
printf "  %-16s %s\n" "Bazarr"       "http://localhost:6767"
printf "  %-16s %s\n" "Jellyseerr"   "http://localhost:5055"
printf "  %-16s %s\n" "qBittorrent"  "http://localhost:8080"
printf "  %-16s %s\n" "FlareSolverr" "http://localhost:8191"
echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${YELLOW}IMPORTANT — qBittorrent initial password:${NC}"
echo "  Since qBittorrent v4.6.1+, the default password is NO LONGER 'adminadmin'."
echo "  A temporary password is generated on first launch. Retrieve it with:"
echo ""
echo -e "    ${BOLD}docker logs qbittorrent 2>&1 | grep 'temporary password'${NC}"
echo ""
echo -e "${BOLD}Next steps:${NC}"
echo "  1. Review and edit .env (timezone, paths)"
echo "  2. Run: docker compose up -d"
echo "  3. Configure services in this order:"
echo "     Prowlarr → qBittorrent → Radarr/Sonarr → Jellyfin → Jellyseerr → Bazarr"
echo ""

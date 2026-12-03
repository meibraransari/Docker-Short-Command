#!/bin/sh

set -eu

# ============================================================
# System-wide Docker shell functions installation
#
# Features:
#   - Works for root and all normal users
#   - Installs Docker shell functions system-wide
#   - Automatically checks for updates when a shell starts
#   - Updates run asynchronously in the background
#   - Completely silent
#   - Uses atomic file replacement
#   - Prevents multiple simultaneous updates
# ============================================================

if ! command -v jq >/dev/null 2>&1; then
    apt-get update
    apt-get install -y jq
fi

ENV_DIR="/etc/docker-env"
PROFILE_FILE="/etc/profile.d/docker-env.sh"
UPDATE_SCRIPT="$ENV_DIR/update.sh"
LOCK_FILE="$ENV_DIR/.update.lock"

DOCKER_URL="https://raw.githubusercontent.com/meibraransari/dotfiles/main/config/docker/docker"
DOCKER_COMPOSE_URL="https://raw.githubusercontent.com/meibraransari/dotfiles/main/config/docker/docker_compose"

echo "Installing system-wide Docker shell functions..."

# ============================================================
# Create system-wide directory
# ============================================================

mkdir -p "$ENV_DIR"

# ============================================================
# Download initial Docker shell functions
# ============================================================

curl -fsSL "$DOCKER_URL" \
    -o "$ENV_DIR/docker"

curl -fsSL "$DOCKER_COMPOSE_URL" \
    -o "$ENV_DIR/docker_compose"

# ============================================================
# Secure permissions
# ============================================================

chmod 644 "$ENV_DIR/docker"
chmod 644 "$ENV_DIR/docker_compose"

# ============================================================
# Create silent background update script
# ============================================================

cat > "$UPDATE_SCRIPT" <<'EOF'
#!/bin/sh

# ============================================================
# Silent asynchronous Docker environment updater
# ============================================================

ENV_DIR="/etc/docker-env"
LOCK_FILE="$ENV_DIR/.update.lock"

DOCKER_URL="https://raw.githubusercontent.com/meibraransari/dotfiles/main/config/docker/docker"
DOCKER_COMPOSE_URL="https://raw.githubusercontent.com/meibraransari/dotfiles/main/config/docker/docker_compose"

# ------------------------------------------------------------
# Prevent multiple update processes from running at once.
# ------------------------------------------------------------

if ! mkdir "$LOCK_FILE" 2>/dev/null; then
    exit 0
fi

# Always remove lock when the script exits.
trap 'rmdir "$LOCK_FILE" 2>/dev/null || true' EXIT INT TERM

# ------------------------------------------------------------
# Temporary files
# ------------------------------------------------------------

TMP_DOCKER="$(mktemp "$ENV_DIR/.docker.XXXXXX")"
TMP_COMPOSE="$(mktemp "$ENV_DIR/.docker_compose.XXXXXX")"

cleanup()
{
    rm -f "$TMP_DOCKER" "$TMP_COMPOSE"
}

trap 'cleanup; rmdir "$LOCK_FILE" 2>/dev/null || true' EXIT INT TERM

# ------------------------------------------------------------
# Download latest files silently.
#
# curl output and errors are redirected to /dev/null so the
# user never sees update activity.
# ------------------------------------------------------------

if ! curl -fsSL \
    --connect-timeout 5 \
    --max-time 30 \
    "$DOCKER_URL" \
    -o "$TMP_DOCKER" \
    >/dev/null 2>&1
then
    exit 0
fi

if ! curl -fsSL \
    --connect-timeout 5 \
    --max-time 30 \
    "$DOCKER_COMPOSE_URL" \
    -o "$TMP_COMPOSE" \
    >/dev/null 2>&1
then
    exit 0
fi

# ------------------------------------------------------------
# Make sure downloaded files are not empty.
# ------------------------------------------------------------

[ -s "$TMP_DOCKER" ] || exit 0
[ -s "$TMP_COMPOSE" ] || exit 0

# ------------------------------------------------------------
# Only replace the existing files if the downloaded files
# are valid.
#
# mv is atomic on the same filesystem.
# ------------------------------------------------------------

chmod 644 "$TMP_DOCKER"
chmod 644 "$TMP_COMPOSE"

mv -f "$TMP_DOCKER" "$ENV_DIR/docker"
mv -f "$TMP_COMPOSE" "$ENV_DIR/docker_compose"

exit 0
EOF

chmod 755 "$UPDATE_SCRIPT"

# ============================================================
# Create global Bash profile
# ============================================================

cat > "$PROFILE_FILE" <<'EOF'
#!/bin/sh

# ============================================================
# System-wide Docker shell functions
# ============================================================

DOCKER_ENV="/etc/docker-env"

# ------------------------------------------------------------
# Load currently installed Docker functions immediately.
#
# This happens BEFORE the background update so the shell does
# not wait for the network or GitHub.
# ------------------------------------------------------------

if [ -f "$DOCKER_ENV/docker" ]; then
    . "$DOCKER_ENV/docker"
fi

if [ -f "$DOCKER_ENV/docker_compose" ]; then
    . "$DOCKER_ENV/docker_compose"
fi

# ------------------------------------------------------------
# Start silent asynchronous update.
#
# Only root is allowed to modify /etc/docker-env.
# Therefore normal users simply skip this.
#
# nohup + background execution means the shell does not wait.
# All output is discarded.
# ------------------------------------------------------------

if [ -n "${BASH_VERSION:-}" ] &&
   [ -x "$DOCKER_ENV/update.sh" ] &&
   [ "$(id -u)" = "0" ]; then

    nohup "$DOCKER_ENV/update.sh" >/dev/null 2>&1 &
    disown
fi

# ------------------------------------------------------------
# Custom aliases
# ------------------------------------------------------------

if [ -n "${BASH_VERSION:-}" ]; then
    alias ll='ls -alsh --color=auto'
fi
EOF

# ============================================================
# Secure permissions
# ============================================================

chmod 644 "$PROFILE_FILE"

# ============================================================
# Installation summary
# ============================================================

echo ""
echo "=========================================="
echo "Docker environment installed system-wide."
echo "=========================================="
echo ""
echo "Installed:"
echo "  $ENV_DIR/docker"
echo "  $ENV_DIR/docker_compose"
echo "  $ENV_DIR/update.sh"
echo "  $PROFILE_FILE"
echo ""
echo "Automatic updates:"
echo "  - Runs when root opens a Bash shell"
echo "  - Runs asynchronously"
echo "  - Completely silent"
echo "  - Prevents concurrent updates"
echo "  - Uses atomic file replacement"
echo ""
echo "To apply immediately in the current shell:"
echo "  . $PROFILE_FILE"
echo ""
echo "Or log out and log back in."

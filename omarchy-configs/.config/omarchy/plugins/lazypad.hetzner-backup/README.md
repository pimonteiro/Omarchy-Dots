# Hetzner Backup (`lazypad.hetzner-backup`)

An **Omarchy** Hyprland status bar widget and control panel for automated, client-side encrypted offsite backups to a **Hetzner Storage Box** via SFTP and **Rclone Crypt (AES-256)**.

Designed to provide quiet status in your Omarchy bar, catch-up scheduling for laptops (`Persistent=true`), live activity logs, dry-run testing, and unified disaster-recovery compatibility with TrueNAS SCALE and VPS nodes.

---

## 1. Overview & Architecture

Unlike generic backup plugins, `lazypad.hetzner-backup` shares the exact encryption cipher (AES-256 Rclone Crypt), directory structure, and storage target as the rest of the homelab:

```
+-----------------------------------------------------------------------------------------+
|                                    Omarchy Laptop                                       |
|                                                                                         |
|  [Status Bar Widget] <-------- [Panel.qml] <-------- [backup-helper.py]                 |
|    (Quiet / Status)        (Control Center)              ^                              |
|                                                          |                              |
|                                            [hetzner-laptop-sync.timer] (Daily @ 03:00)  |
|                                                          v                              |
|                                        [sync_laptop_hetzner.sh]                         |
|                                        (Client-side AES-256 Crypt)                      |
+----------------------------------------------------------|------------------------------+
                                                           | Outbound SFTP (Port 23)
                                                           v
                                            +------------------------------+
                                            |     Hetzner Storage Box      |
                                            | (u648679.your-storagebox.de) |
                                            |   backups/personal/laptop/   |
                                            +------------------------------+
```

### Why Rclone Crypt over Restic for this Setup?
- **Unified Encryption & Storage:** Your Storage Box contains matching encrypted structures for TrueNAS (`backups/homelab/*`), VPS (`backups/homelab/vps-m`), and Laptop (`backups/personal/laptop`).
- **Zero Lock-In:** Files can be decrypted and restored from any machine running `rclone` with your password and salt.
- **Laptop Life Aware:** Catches up when waking from sleep via systemd user timer `Persistent=true`, avoiding missing scheduled runs.

---

## 2. Key Features

- **Glanceable Status in Omarchy Bar:**
  - 󰆓 **Healthy:** Clean subdued icon when backups are current.
  - 󰑐 **Syncing:** Spinning animation showing active transfer in real time.
  - 󰆓 **Warning (Amber):** Alerts you if the last backup is older than 3 days.
  - 󰆓 **Error (Red):** Alerts you if the last backup failed.
- **Interactive Control Panel:**
  - Click widget on bar (or right-click to trigger instant backup).
  - Inspect last run time, duration, and summary stats.
  - One-click **"Backup Now"** and **"Dry Run"** buttons.
  - Expandable **Recent Logs** viewer with copy-to-clipboard button.
  - Real-time directory size inspection for all configured backup paths.
- **Automated Scheduling:**
  - Systemd user timer (`hetzner-laptop-sync.timer`) running daily at 03:00 AM with randomized delay and sleep-catchup.
- **Discord Alerts:**
  - Optional Discord webhook notifications on backup success or failure.

---

## 3. Directory Structure

```
~/.config/omarchy/plugins/lazypad.hetzner-backup/
├── manifest.json              # Omarchy plugin registration and schema
├── BarWidget.qml              # Minimal entry point
├── Panel.qml                  # Full Quickshell interactive panel & bar button
├── backup-helper.py           # Python JSON bridge for status, logs, actions
├── README.md                  # This documentation
└── systemd/
    ├── hetzner-laptop-sync.service  # Systemd user service
    └── hetzner-laptop-sync.timer    # Systemd user timer (daily schedule)
```

External dependencies and config files:
- **Configuration:** `~/.config/hetzner-backup/laptop.env`
- **Execution Script:** `~/.local/bin/sync_laptop_hetzner.sh` (source: `iac/scripts/sync_laptop_hetzner.sh`)
- **Systemd User Units:** `~/.config/systemd/user/hetzner-laptop-sync.{service,timer}`
- **Log File:** `~/.local/state/hetzner-backup/laptop-sync.log`

---

## 4. Prerequisites

1. **Rclone & SSH:**
   ```bash
   sudo pacman -S rclone openssh
   ```

2. **Hetzner Storage Box SSH Key Access:**
   Ensure port 23 SSH key authentication is configured in `~/.ssh/config`:
   ```ssh-config
   Host hetzner-box
       Hostname uXXXXXX.your-storagebox.de
       Port 23
       User uXXXXXX
       IdentityFile ~/.ssh/id_ed25519
   ```
   Install the public key onto the Storage Box:
   ```bash
   ssh-copy-id -p 23 -s -i ~/.ssh/id_ed25519.pub uXXXXXX@uXXXXXX.your-storagebox.de
   ```

---

## 5. Configuration (`laptop.env`)

Create or edit `~/.config/hetzner-backup/laptop.env` (`chmod 600`):

```bash
# Hetzner Storage Box Connection Details
HETZNER_USER="u648679"
HETZNER_HOST="u648679.your-storagebox.de"
HETZNER_PORT="23"
SSH_KEY_PATH="~/.ssh/id_ed25519"

# Rclone Crypt Credentials (Client-side AES-256 Encryption)
# MUST match the password and salt stored in your password manager!
CRYPT_PASSWORD="your-strong-crypt-password"
CRYPT_SALT="your-strong-crypt-salt"

# Filename Encryption: 'off', 'standard', or 'obfuscate'
FILENAME_ENCRYPTION="off"
DIRECTORY_NAME_ENCRYPTION="false"

# Base Remote Folder on Storage Box
REMOTE_BASE_DIR="backups/personal/laptop"

# Log File Path
LOG_FILE="$HOME/.local/state/hetzner-backup/laptop-sync.log"

# Optional: Discord Webhook Notification
# DISCORD_WEBHOOK_URL="https://discord.com/api/webhooks/..."
```

---

## 6. Installation & Activation

### Step 1: Install Script Symlink
```bash
ln -sf /path/to/Mimisbrunnr-k8s/iac/scripts/sync_laptop_hetzner.sh ~/.local/bin/sync_laptop_hetzner.sh
chmod +x ~/.local/bin/sync_laptop_hetzner.sh
```

### Step 2: Install Systemd User Timer
```bash
mkdir -p ~/.config/systemd/user
cp ~/.config/omarchy/plugins/lazypad.hetzner-backup/systemd/hetzner-laptop-sync.* ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now hetzner-laptop-sync.timer
```

Verify timer status:
```bash
systemctl --user list-timers hetzner-laptop-sync.timer
```

### Step 3: Enable the Omarchy Shell Plugin
```bash
# Validate plugin manifest
omarchy plugin validate ~/.config/omarchy/plugins/lazypad.hetzner-backup

# Enable plugin on the right section of the status bar
omarchy plugin enable lazypad.hetzner-backup --section right
```

---

## 7. Keyboard Shortcuts (In Panel)

When the panel is open:
- `b`: Start backup immediately.
- `d`: Start dry-run test.
- `l`: Toggle recent log view.
- `r`: Refresh status.
- `c`: Cancel active backup.
- `Esc`: Close panel.

---

## 8. CLI & Helper Commands

The backend helper can be executed directly from terminal or scripts:

```bash
# Inspect status as JSON
~/.config/omarchy/plugins/lazypad.hetzner-backup/backup-helper.py status

# Trigger backup
~/.config/omarchy/plugins/lazypad.hetzner-backup/backup-helper.py backup

# Trigger dry-run preview
~/.config/omarchy/plugins/lazypad.hetzner-backup/backup-helper.py dry-run

# Cancel active backup
~/.config/omarchy/plugins/lazypad.hetzner-backup/backup-helper.py cancel

# View recent logs
~/.config/omarchy/plugins/lazypad.hetzner-backup/backup-helper.py logs 50

# Test Storage Box connectivity
~/.config/omarchy/plugins/lazypad.hetzner-backup/backup-helper.py ping

# Query via Omarchy IPC
omarchy-shell lazypad.hetzner-backup status
omarchy-shell lazypad.hetzner-backup refresh
```

---

## 9. Disaster Recovery & Manual Restore

If this laptop is lost or completely wiped:

1. Install `rclone` on any machine:
   ```bash
   sudo pacman -S rclone # or: curl https://rclone.org/install.sh | sudo bash
   ```
2. Configure temporary `~/.config/rclone/rclone.conf`:
   ```ini
   [hetzner-sftp]
   type = sftp
   host = u648679.your-storagebox.de
   port = 23
   user = u648679
   key_file = ~/.ssh/id_ed25519

   [hetzner-crypt]
   type = crypt
   remote = hetzner-sftp:backups/personal/laptop
   filename_encryption = off
   directory_name_encryption = false
   password = YOUR_CRYPT_PASSWORD
   password2 = YOUR_CRYPT_SALT
   ```
3. List and restore files:
   ```bash
   # List decrypted files
   rclone ls hetzner-crypt:

   # Restore Obsidian notes
   rclone copy hetzner-crypt:Documents/Obsidian ~/Documents/Obsidian --progress

   # Restore dotfiles & configs
   rclone copy hetzner-crypt:.config ~/.config --progress
   ```

---

## 10. Sharing & Dotfiles Maintenance

This plugin is version-controlled in `~/Omarchy-Dots/omarchy-configs/.config/omarchy/plugins/lazypad.hetzner-backup/`.
When updating or sharing dotfiles, commit and push:

```bash
cd ~/Omarchy-Dots
git add omarchy-configs/.config/omarchy/plugins/lazypad.hetzner-backup
git commit -m "feat(plugin): add lazypad.hetzner-backup Omarchy shell plugin"
git push
```

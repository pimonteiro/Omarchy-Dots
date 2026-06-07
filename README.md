# Omarchy Dotfiles

My personal dotfiles for [Omarchy](https://omarchy.org/) / Hyprland, managed with GNU Stow.

## 🚀 Recovery Instructions

If you are on a new machine or have wiped your laptop, follow these steps to restore your configurations.

### 1. Prerequisites
Ensure you have Git and GNU Stow installed. On Omarchy/Arch:
```bash
omarchy pkg add git stow
```

### 2. Clone the Repository
Clone your dots into your home directory:
```bash
git clone https://github.com/pimonteiro/Omarchy-Dots.git ~/Omarchy-Dots
```

### 3. Restore Symlinks with Stow
Navigate to the repository and use Stow to link the configurations back to your `~/.config` folder:
```bash
cd ~/Omarchy-Dots
stow -v -t ~ omarchy-configs
```
*Note: If any configuration folders already exist in `~/.config`, Stow may report a conflict. You should move or delete the existing folders before running the Stow command.*

### 4. Refresh System
After linking, you may need to refresh Omarchy components:
```bash
omarchy refresh waybar
omarchy refresh hyprland
```

---

## 🛠 Maintenance

### Adding New Configs
To add a new application config to this repo:
1. Move the folder from `~/.config/` to `~/Omarchy-Dots/omarchy-configs/.config/`.
2. Run `stow -v -t ~ omarchy-configs` from the repo root.
3. Commit and push.

### Updating Existing Configs
Since the files in `~/.config` are symlinks, just edit them as usual. When ready to save:
```bash
cd ~/Omarchy-Dots
git add .
git commit -m "Update configurations"
git push
```

## 🔄 Omarchy Updates & Refreshes

### How it works
- **`omarchy update`**: Updates system source files. Usually doesn't touch your `~/.config` symlinks.
- **`omarchy refresh <app>`**: Resets a specific config to defaults. This **breaks the symlink** by moving it to a backup and creating a fresh physical folder.

### Handling a Refresh
If a symlink is broken by an Omarchy refresh, you have two options:

#### Option A: Adopt New Defaults
If you want to keep the new Omarchy changes in your repository:
1. Delete the old folder in your repo: `rm -rf ~/Omarchy-Dots/omarchy-configs/.config/<app>`
2. Move the new folder into the repo: `mv ~/.config/<app> ~/Omarchy-Dots/omarchy-configs/.config/`
3. Re-link: `cd ~/Omarchy-Dots && stow -v -t ~ omarchy-configs`
4. Use `git diff` to see what changed!

#### Option B: Revert to Your Saved Dots
If you want to discard the Omarchy refresh and go back to your backup:
1. Delete the fresh folder created by Omarchy: `rm -rf ~/.config/<app>`
2. Re-link your saved version: `cd ~/Omarchy-Dots && stow -v -t ~ omarchy-configs` 

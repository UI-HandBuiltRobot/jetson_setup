# Jetson Setup Script (ROS 2 Jazzy, Ubuntu 24.04)

This repository contains the setup script for the course's **Jetson Orin Nano**
(JetPack 7, Ubuntu 24.04). It installs the NVIDIA JetPack packages, **ROS 2
Jazzy**, common robotics dependencies, development tools, IDEs, a web browser,
and the hardware support used in the lab. It also sets up a firewall and the
ROS 2 network settings so the Jetson talks only to the team's laptop.

> **TL;DR:** Clone the repo, run `bash jetson_setup.sh`, answer two questions
> (the laptop's IP address and your team number), reboot, and add the lines it
> prints to the laptop's `~/.bashrc`.

Full instructions are in the course sheet *Lab: Jetson Setup*.

---

## Running It

```bash
sudo apt-get update && sudo apt-get install -y git   # a fresh Jetson may not have git
cd ~
git clone https://github.com/UI-HandBuiltRobot/jetson_setup.git
cd ~/jetson_setup
bash jetson_setup.sh     # don't use sudo; the script asks for the password when it needs it
sudo reboot
```

The script asks for:

- **The laptop's IP address.** Used for the firewall rules and for ROS 2
  discovery. Find it on the laptop with `ip route get 1.1.1.1 | grep -oP 'src \K\S+'`.
- **Your team number.** Used as `ROS_DOMAIN_ID`.

At the end it prints the Jetson's IP address and the lines to add to the
laptop's `~/.bashrc`, plus a talker/listener test. The same text is saved in
the log file.

---

## What the Script Does

### System Setup
- Creates a timestamped log of all output in `log/`
- Works from wherever the repo is cloned (paths are relative to the script's folder)
- Updates and upgrades the system (`apt-get update`, `apt-get upgrade`)
- Installs the full **NVIDIA JetPack** stack (`nvidia-jetpack`: CUDA, cuDNN, TensorRT, ...)
  (`--allow-downgrades`, because JetPack pins exact versions of some CUDA tools)
- On a minimized image, runs `unminimize` to restore `man` pages, documentation and standard tools

### ROS 2 Installation
- Installs **ROS 2 Jazzy Desktop** (via [Tiryoh/ros2_setup_scripts_ubuntu](https://github.com/Tiryoh/ros2_setup_scripts_ubuntu))
- Skips the install if `/opt/ros/jazzy` already exists
- Installs `ros-jazzy-vision-msgs`

### Development Tools
- Git
- Python 3: `pip`, `pydantic`, `vcstool`, `virtualenv`, `venv`
- `v4l-utils` for USB cameras

### IDEs and Applications
- Arduino IDE 1.8.19 (the ARM64 tarball, downloaded by the script and installed to `/opt`)
- VS Code (the newest ARM64 `.deb`, downloaded by the script)
- Firefox (Snap); the Jetson image has no browser
- Snap installs wait for `snapd` to be ready and retry up to 3 times (snapd may be restarting after the upgrade)
- `guvcview` for testing the camera

### Networking and Remote Access
- Installs `openssh-server`
- Installs and enables the **UFW** firewall (switching to the legacy `iptables`
  back end, which UFW needs on the Jetson)
- Allows SSH (22/tcp), RDP (3389/tcp) and ROS 2 (UDP) **only from the team laptop's IP**
- Adds a ROS 2 block to `~/.bashrc`, replaced (not duplicated) on re-runs:
  - sources `/opt/ros/jazzy/setup.bash`
  - `ROS_DOMAIN_ID` = team number
  - `ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST` and `ROS_STATIC_PEERS` = laptop IP
    (unicast discovery with the laptop only)

### Hardware and Device Support
- Adds the user to the `dialout` group (serial ports for the Arduino)
- Copies the udev rules for the **Hiwonder xArm** to `/etc/udev/rules.d/` and reloads them
- Includes a test script for checking the arm connection

### GitHub
- Generates an SSH key (`~/.ssh/id_ed25519`, no passphrase) to use as the team
  repository's deploy key, and sets the Git user name, email and default branch

---

## Repository Contents

```text
.
├── jetson_setup.sh              # Main setup script (this is the point of the repo)
├── 99-xarm.rules                # udev rules for the Hiwonder xArm
├── test_xarm_connection.py      # Arm connection test script
├── startwm.sh                   # XRDP window manager script (not used by the current script)
├── log/                         # Setup logs (created by the script)
└── README.md
```

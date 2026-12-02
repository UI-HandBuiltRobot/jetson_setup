#!/bin/bash
set -e # exit on error


# PATHS
# WS_DIR is the folder this script lives in (found with pwd), so every path below
# works no matter where the repo is cloned or where the script is launched from
WS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$WS_DIR"
ROS2_INSTALL_FOLDER_PATH="$HOME/ros2_setup_scripts_ubuntu"
ROS_DISTRO="jazzy"
ROS2_JAZZY_PATH="/opt/ros/$ROS_DISTRO"
LOG_PATH="$WS_DIR/log"
USER=$(whoami)

# CREATE LOG FILE TO SAVE OUTPUT DATA
echo "Creating Log File"
mkdir -p "$LOG_PATH" # no error if it already exists
exec > >(tee -a "$LOG_PATH/setup_script_output_$(date +%m%d%Y_%H%M%S).log") 2>&1
sleep .1 # Sleep command for some reason stops the hanging caused by redirecting output


# LOAD USER DATA FOR LATER USE
while true; do
    # Inner double quotes must stay escaped: unescaped, the "|" becomes a real pipe and LAPTOP_IP is never set
    read -p "Enter the laptop's static IP address using the lookup table or find from the laptop directly (\"ip route get 1.1.1.1 | grep -oP 'src \K\S+'\" or \"ip -4 a\" and it would be wlan or similar): " LAPTOP_IP

    if [[ "$LAPTOP_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
        break
    fi

    echo "Invalid IP address. Please try again."
done
# USED FOR UFW RULES
echo "Laptop IP: $LAPTOP_IP"

if ! ping -c 1 -W 1 "$LAPTOP_IP" &>/dev/null; then
    echo "Warning: Could not reach $LAPTOP_IP"
fi

while true; do
    read -p "Enter your team number: " TEAM_NUMBER

    if [[ "$TEAM_NUMBER" =~ ^[0-9]+$ ]]; then
        break
    fi

    echo "Invalid input. Please enter a number."
done

# USED FOR ROS_DOMAIN_ID
TEAM_NUMBER=$((10#$TEAM_NUMBER))


# UPDATE AND UPGRADE SYSTEM
echo -e "Updating, upgrading, and install Nvidia packages"
sudo apt-get update -y
# --allow-downgrades: JetPack pins exact versions of some CUDA tools (gds-tools, libcufile,
# nsight-*). If newer ones are installed, apt must roll them back, and with -y it refuses
# ("Packages were downgraded and -y was used without --allow-downgrades") unless told it may.
sudo apt-get upgrade -y --allow-downgrades
sudo apt-get install nvidia-jetpack -y --allow-downgrades # install full nvidia packages (cuda, tensor, etc.)

# RESTORE THE FULL UBUNTU SYSTEM (man pages, docs, standard tools) ON A MINIMIZED IMAGE
# A minimized image has /etc/dpkg/dpkg.cfg.d/excludes; skip this on a full image or a rerun.
# unminimize asks "continue? [y/N]", so "yes" answers it. It reinstalls many packages and takes a while.
if [ -f /etc/dpkg/dpkg.cfg.d/excludes ]; then
    echo -e "Unminimizing the system (restoring man pages and documentation)"
    sudo apt-get install unminimize -y # Ubuntu 24.04 ships the command as its own package
    yes | sudo unminimize
else
    echo -e "System is not minimized. Skipping unminimize"
fi


# INSTALL ROS2 JAZZY FOR 24.04
echo -e "Install ROS2 Jazzy"


# Check if ROS2 Jazzy is installed. Check the package, not the /opt/ros/jazzy folder:
# the folder exists after a half-finished install, which would then never be repaired
if dpkg -s ros-$ROS_DISTRO-desktop &>/dev/null; then
    echo -e "ROS2 Jazzy already installed. Skipping ROS2 installation"
else
    #Check if ROS2 Install script folder exists and clone if it does not
    if [ -d "$ROS2_INSTALL_FOLDER_PATH" ]; then
        echo "The folder exists. Skipping git clone"
    else
        git clone https://github.com/Tiryoh/ros2_setup_scripts_ubuntu.git "$ROS2_INSTALL_FOLDER_PATH"
    fi

    cd "$ROS2_INSTALL_FOLDER_PATH"
    ./ros2-jazzy-desktop-main.sh # Install Jazzy

    cd "$WS_DIR"
    chmod -R u+w "$ROS2_INSTALL_FOLDER_PATH"
    rm -rv "$ROS2_INSTALL_FOLDER_PATH" #remove install scripts to save space
fi


# Navigate back to workspace directory
cd "$WS_DIR"


# INSTALL ROS PACKAGES
echo -e "Installing ROS2 Packages"
sudo apt-get install ros-$ROS_DISTRO-vision-msgs -y
sudo apt-get install git -y
sudo apt-get install python3-pip -y
sudo -H apt-get install python3-pydantic -y
sudo apt-get install python3-vcstool -y
sudo apt-get install python3-virtualenv -y
sudo apt-get install v4l-utils -y
sudo apt-get install python3-venv -y


# INSTALL FIREWALL
echo -e "Installing and Enabling Firewall"
sudo apt-get install ufw -y
sudo update-alternatives --set iptables /usr/sbin/iptables-legacy # Need to force back to legacy for ufw to work
sudo update-alternatives --set ip6tables /usr/sbin/ip6tables-legacy # Same for IP6 values
sudo ufw allow from "$LAPTOP_IP" to any port 22 proto tcp # ssh
sudo ufw allow from "$LAPTOP_IP" to any port 3389 proto tcp # rdp
sudo ufw allow from "$LAPTOP_IP" proto udp # udp ROS2 unicast 
sudo ufw --force enable

# INSTALL ARDUINO IDE and VSCODE
echo -e "Installing IDE and VScode"

# The Arduino snap does not work on the Jetson, so download the ARM64 tarball instead
if [ -d /opt/arduino-1.8.19 ]; then
    echo -e "Arduino IDE already installed. Skipping"
else
    ARDUINO_TAR="$WS_DIR/arduino-1.8.19-linuxaarch64.tar.xz"
    rm -rf "$ARDUINO_TAR" "$WS_DIR/arduino-1.8.19" # remove leftovers from an earlier run
    wget -O "$ARDUINO_TAR" \
      "https://downloads.arduino.cc/arduino-1.8.19-linuxaarch64.tar.xz"
    tar -xf "$ARDUINO_TAR" -C "$WS_DIR"
    sudo mv "$WS_DIR/arduino-1.8.19" /opt/
    sudo /opt/arduino-1.8.19/install.sh # adds the menu entry and icon
    rm -f "$ARDUINO_TAR"
fi

if dpkg -s code &>/dev/null; then
    echo -e "VS Code already installed. Skipping (it updates through apt from Microsoft's repository)"
else
    CODE_DEB="$WS_DIR/code.deb"
    sudo rm -f "$CODE_DEB" # remove a partial download from an earlier run
    wget -O "$CODE_DEB" \
      "https://code.visualstudio.com/sha/download?build=stable&os=linux-deb-arm64" # download newest version of code
    sudo chown root:root "$CODE_DEB" # apt reads local .deb files as its own user, so it needs read access
    sudo chmod 644 "$CODE_DEB"
    echo "code code/add-microsoft-repo boolean true" | sudo debconf-set-selections
    # apt-get (not dpkg -i) installs a local .deb together with its dependencies in one step
    sudo apt-get install -y "$CODE_DEB"
    sudo rm -f "$CODE_DEB"
fi


# ADD TO DIALOUT GROUP TO ACCESS SERIAL PORTS FOR ARDUINO IDE
sudo usermod -a -G dialout $USER
sudo apt-get install openssh-server -y


# INSTALL ADDITIONAL APPLICATIONS
echo -e "Installing Additional Applications"
sudo apt-get install guvcview -y # install guvcview for testing and adjusting camera settings

# Web browser (the Jetson image has none); needed for GitHub deploy keys.
# Snap does not work on the Jetson, so install Chrome from Google's .deb instead of Firefox.
# The Jetson is ARM64, so this is the arm64 package (the amd64 one will not install).
if dpkg -s google-chrome-stable &>/dev/null; then
    echo -e "Chrome already installed. Skipping (it updates through apt from Google's repository)"
else
    CHROME_DEB="$WS_DIR/google-chrome-stable_current_arm64.deb"
    sudo rm -f "$CHROME_DEB" # remove a partial download from an earlier run
    wget -O "$CHROME_DEB" \
      "https://dl.google.com/linux/direct/google-chrome-stable_current_arm64.deb"
    sudo chown root:root "$CHROME_DEB" # apt reads local .deb files as its own user, so it needs read access
    sudo chmod 644 "$CHROME_DEB"
    sudo apt-get install -y "$CHROME_DEB" # installs the .deb together with its dependencies
    sudo rm -f "$CHROME_DEB"
fi


# ADD UDEV RULES FOR HIWONDER ARM
echo -e "Adding Hiwonder x-Arm Udev Rules"
sudo cp "$WS_DIR/99-xarm.rules" /etc/udev/rules.d/99-xarm.rules
sudo udevadm control --reload-rules # reload udev rules to apply changes

# INJECT TO BASHRC
echo -e "Injecting environment variables into ~/.bashrc"
BASHRC="$HOME/.bashrc"
BLOCK_START="# >>> jetson_setup ROS 2 configuration >>>"
BLOCK_END="# <<< jetson_setup ROS 2 configuration <<<"
touch "$BASHRC"
sed -i "/^$BLOCK_START\$/,/^$BLOCK_END\$/d" "$BASHRC" # remove block from a previous run so re-running does not duplicate it

# Unquoted EOF: ROS_DISTRO, TEAM_NUMBER and LAPTOP_IP are filled in now, when the block is written
cat << EOF >> "$BASHRC"
$BLOCK_START
# Source the ROS 2 install in /opt
if [ -f /opt/ros/$ROS_DISTRO/setup.bash ]; then
    source /opt/ros/$ROS_DISTRO/setup.bash
fi

# One domain per team pair
export ROS_DOMAIN_ID=$TEAM_NUMBER

# Peer-to-peer unicast discovery with the team laptop:
# LOCALHOST turns off multicast discovery on the network, and
# ROS_STATIC_PEERS adds the laptop as the one unicast peer.
export ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST
export ROS_STATIC_PEERS=$LAPTOP_IP
$BLOCK_END
EOF

# SETUP GITHUB
echo -e "Setting up SSH Keys for GitHub"
# Keep an existing key: replacing it would break a deploy key already added to GitHub
if [ -f ~/.ssh/id_ed25519 ]; then
    echo -e "SSH key ~/.ssh/id_ed25519 already exists. Keeping it"
else
    ssh-keygen -t ed25519 -C "ME Hand Built Robot Deploy Key for Git Control" -f ~/.ssh/id_ed25519 -N "" # generate new SSH key pair with empty passphrase
fi
eval "$(ssh-agent -s)" # start the ssh-agent in the background
ssh-add ~/.ssh/id_ed25519 # add the private key to the ssh-agent
git config --global user.name "$USER" # set global git username
git config --global user.email "$USER@example.com" # set global git email
git config --global init.defaultBranch main # set default git branch name to main


# CLEANUP OLD PACKAGES
echo -e "Running autoremove to delete unused packages"
sudo apt-get autoremove -y # optional cleanup?


# PRINT THE MATCHING LAPTOP SETUP
# Find the IP this Jetson uses to reach the laptop ("|| true" so a failed lookup does not stop the script)
JETSON_IP=$(ip route get "$LAPTOP_IP" 2>/dev/null | grep -oP 'src \K\S+' || true)
if [ -z "$JETSON_IP" ]; then
    JETSON_IP=$(hostname -I 2>/dev/null | awk '{print $1}' || true)
fi
if [ -z "$JETSON_IP" ]; then
    JETSON_IP="<JETSON_IP>"
    echo "Warning: Could not determine this Jetson's IP. Replace <JETSON_IP> below with the output of \"ip -4 a\""
fi

cat << EOF

============================================================
 JETSON SETUP COMPLETE - NOW SET UP THE LAPTOP ($LAPTOP_IP)
============================================================
 Jetson IP:     $JETSON_IP
 Team number:   $TEAM_NUMBER (ROS_DOMAIN_ID)

 1) Add these lines to the end of ~/.bashrc on the laptop
    (change "$ROS_DISTRO" if the laptop runs a different ROS 2 distro):

source /opt/ros/$ROS_DISTRO/setup.bash
export ROS_DOMAIN_ID=$TEAM_NUMBER
export ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST
export ROS_STATIC_PEERS=$JETSON_IP

 2) Open a new terminal on BOTH machines (or run "source ~/.bashrc"),
    then test the connection:

    Jetson:  ros2 run demo_nodes_cpp talker
    Laptop:  ros2 run demo_nodes_cpp listener

 These instructions are also saved in the log file in $LOG_PATH
============================================================
EOF

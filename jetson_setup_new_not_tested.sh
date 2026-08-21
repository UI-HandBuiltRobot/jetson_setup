#!/bin/bash
set -e # exit on error


# PATHS
ROS2_INSTALL_FOLDER_PATH="./ros2_setup_scripts_ubuntu"
ROS2_HUMBLE_PATH="/opt/ros/jazzy"
WS_DIR=$(pwd)
LOG_PATH="./log"
USER=$(whoami)
ROS_DISTRO="jazzy"

# CREATE LOG FILE TO SAVE OUTPUT DATA
echo "Creating Log File"
if [ -d "$LOG_PATH" ]; then
    exec > >(tee -a ./log/setup_script_output_$(date +%m%d%Y_%H%M%S).log) 2>&1
    sleep .1 # Sleep command for some reason stops the hanging caused by redirecting output
else
    mkdir -p ./log/
    exec > >(tee -a ./log/setup_script_output_$(date +%m%d%Y_%H%M%S).log) 2>&1
    sleep .1 # Sleep command for some reason stops the hanging caused by redirecting output
fi


# LOAD USER DATA FOR LATER USE
while true; do
    read -p "Enter the laptop's static IP address using the lookup table or find from the laptop directly ("ip route get 1.1.1.1 | grep -oP 'src \K\S+'" or "ip -4 a" and it would be wlan or similar): " LAPTOP_IP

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
sudo apt-get upgrade -y
sudo apt-get install nvidia-jetpack -y # install full nvidia packages (cuda, tensor, etc.)


# INSTALL ROS2 JAZZY FOR 24.04
echo -e "Install ROS2 Jazzy"


# Check if ROS2 Jazzy is installed
if [ -d "$ROS2_JAZZY_PATH" ]; then
    echo -e "ROS2 Jazzy already installed. Skipping ROS2 installation"
else
    cd ~/

    #Check if ROS2 Install script folder exists and clone if it does not
    if [ -d "$ROS2_INSTALL_FOLDER_PATH" ]; then
        echo "The folder exists. Skipping git clone"
    else
        git clone https://github.com/Tiryoh/ros2_setup_scripts_ubuntu.git
    fi
 
    cd ros2_setup_scripts_ubuntu 
    ./ros2-jazzy-desktop-main.sh # Install Jazzy

    cd ../ 
    chmod -R u+w "$ROS2_INSTALL_FOLDER_PATH"
    rm -rv "$ROS2_INSTALL_FOLDER_PATH" #remove install scripts to save space
fi


# Navigate back to workspace directory
cd $WS_DIR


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
sudo snap install arduino

wget -O ~/jetson_setup/code.deb \
  "https://code.visualstudio.com/sha/download?build=stable&os=linux-deb-arm64" # download newest version of code
sudo chmod 777 code.deb # make code.deb readable and executable by all users
sudo chown root:root code.deb # change ownership of code.deb to root
echo "code code/add-microsoft-repo boolean true" | sudo debconf-set-selections
sudo dpkg -i code.deb
sudo apt-get install -f 


# ADD TO DIALOUT GROUP TO ACCESS SERIAL PORTS FOR ARDUINO IDE
sudo usermod -a -G dialout $USER
sudo apt-get install openssh-server


# INSTALL ADDITIONAL APPLICATIONS
echo -e "Installing Additional Applications"
sudo apt-get install guvcview -y # install guvcview for testing and adjusting camera settings


# ADD UDEV RULES FOR HIWONDER ARM
echo -e "Adding Hiwonder x-Arm Udev Rules"
sudo cp 99-xarm.rules /etc/udev/rules.d/99-xarm.rules
sudo udevadm control --reload-rules # reload udev rules to apply changes

# INJECT TO BASHRC
echo -e "Injecting environment variables into ~/.bashrc"
cat << EOF >> ~/.bashrc

# ROS 2 configuration
source /opt/ros/$ROS_DISTRO/setup.bash
export ROS_DOMAIN_ID=$TEAM_NUMBER

EOF

# SETUP GITHUB
echo -e "Setting up SSH Keys for GitHub"
ssh-keygen -t ed25519 -C "ME Hand Built Robot Deploy Key for Git Control" -f ~/.ssh/id_ed25519 -N "" # generate new SSH key pair with empty passphrase
eval "$(ssh-agent -s)" # start the ssh-agent in the background
ssh-add ~/.ssh/id_ed25519 # add the private key to the ssh-agent
git config --global user.name "$USER" # set global git username
git config --global user.email "$USER@example.com" # set global git email
git config --global init.defaultBranch main # set default git branch name to main


# CLEANUP OLD PACKAGES
echo -e "Running autoremove to delete unused packages"
sudo apt-get autoremove -y # optional cleanup?

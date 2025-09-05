#!/bin/bash

set -e

echo "Installing Docker (if not already installed)..."
if ! command -v docker &> /dev/null; then
    echo "Docker not found. Installing..."
    sudo apt-get update
    sudo apt-get install -y docker.io
fi

echo "Adding current user to docker group..."
sudo groupadd docker || true
sudo usermod -aG docker $USER

echo "Building Docker image..."
docker build -t kmake-image .

echo "Setting up Docker aliases..."
{
    echo ""
    echo "# kmake-image Docker aliases"
    echo "alias kmake-image-run='docker run -it --rm --user \$(id -u):\$(id -g) --workdir=\"\$PWD\" -v \"\$(dirname \$PWD)\":\"\$(dirname \$PWD)\" kmake-image'"
    echo "alias kmake='kmake-image-run make'"
} >> ~/.bashrc

echo "Cloning Qualcomm Linux kernel tree..."
git clone --branch qcom-next https://github.com/qualcomm-linux/kernel.git ../kernel

echo "Downloading ramdisk and systemd boot binaries..."
mkdir -p ../artifacts
cd ../artifacts

# Ramdisk
wget -O ../artifacts/ramdisk.gz https://snapshots.linaro.org/member-builds/qcomlt/testimages/arm64/1379/initramfs-test-image-qemuarm64-20230321073831-1379.rootfs.cpio.gz

# Systemd boot binaries
wget -O ../artifacts/systemd-boot-efi.deb http://ports.ubuntu.com/pool/universe/s/systemd/systemd-boot-efi_255.4-1ubuntu8_arm64.deb
dpkg-deb -xv ../artifacts/systemd-boot-efi.deb ../artifacts/systemd

echo "Environment setup complete. Please restart your terminal or run 'source ~/.bashrc' to activate aliases."

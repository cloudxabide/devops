#!/bin/bash

# Purpose:  Register host, manage Repos, update host, fix grub
# Prereqs:  You will need to export a registration code for whichever OS are working with here.
#           REGCODE - code to register node
#           REGEMAIL (optional) - used for SUES reg
#   RunAs:  root

# TODO - add check to make this is run as root
#        check for REGCODE and REGEMAIL

# Determine what OS/Release we are working with
if [ -f /etc/os-release ]; then
    # Source the file to load the variables
    source /etc/os-release
    OS=$ID
    VERSION=$VERSION_ID
    NAME=$PRETTY_NAME
else
    # Fallback for very old systems (e.g., SLES 11)
    OS=$(uname -s)
    VERSION=$(uname -r)
    NAME=$OS
fi
ARCH=$(uname -m)

echo "Operating System: $OS"
echo "Version: $VERSION"
echo "Full Name: $NAME"

# Prompt for RGS registration unless USE_RGS was pre-exported
if [ -z "${USE_RGS+x}" ]; then
    read -t 5 -p "Is this an RGS host? [y/N] (defaulting to N in 5s): " _rgs_answer || true
    case "${_rgs_answer,,}" in
        y|yes) USE_RGS=true ;;
        *)     USE_RGS=false ;;
    esac
    echo "USE_RGS=${USE_RGS}"
fi

# So... about "having a single script for multiple variants...
# This code determines which OS (and whether we are using RGS) then registers node and adds a repo
case "$ID" in
  suse | opensuse* | sles | sled)
    echo "This is SUSE"
    DISTRO=$(. /etc/os-release && echo "sles${VERSION_ID%%.*}" | tr '[:upper:]' '[:lower:]')
    case "$USE_RGS" in 
      true|1)
        SUSEConnect --url https://rgscc.ranchergovernment.com --write-config -r $REGCODE
      ;; 
      *)
        # TODO: so much wrong here, need to first check if we are already registered.  THEN.. if email and regcode are set, proceed.  Sheesh
        SUSEConnect -e $REGEMAIL -r $REGCODE
      ;;
    esac
    SUSEConnect -p "PackageHub/${VERSION}/${ARCH}"
  ;;
  ubuntu)
    echo "This is Ubuntu"
    pro attach $REGCODE
  ;;
  *)
    echo "Unknown or unsupported OS: $ID"
  ;;
esac

# Update GRUB prior to update so that grub tweaks get applied by any updates that modify grub
cp /etc/default/grub /etc/default/grub.orig
sed -i -e 's/#GRUB_SAVEDEFAULT/GRUB_SAVEDEFAULT/g' /etc/default/grub
sed -i -e 's/# GRUB_SAVEDEFAULT="true"/GRUB_SAVEDEFAULT="true"/g' /etc/default/grub

# OS_PROBER (only useful on physical hosts, which may dual-boot)
if systemd-detect-virt -q; then
  echo "Virtual host detected ($(systemd-detect-virt)) - skipping OS_PROBER setup"
else
  echo "Physical host detected - enabling OS_PROBER"
  sed -i -e 's/GRUB_DISABLE_OS_PROBER="true"/GRUB_DISABLE_OS_PROBER="false"/' /etc/default/grub
  case "$ID" in
    suse | opensuse* | sles | sled)
      echo "This is SUSE"
      # TODO: SLES 16 needs PackageHub enabled
      case $VERSION in
        16.0)
          SUSEConnect -p PackageHub/16.0/x86_64
        ;;
      esac
      zypper refresh
      zypper --non-interactive install --auto-agree-with-licenses os-prober
    ;;
  esac
fi

# Update Host
case "$ID" in
  suse | opensuse* | sles | sled)
    echo "This is SUSE"
    zypper --non-interactive update
  ;;
  ubuntu)
    echo "This is Ubuntu"
    apt update && apt -y upgrade
  ;;
  *)
    echo "Unknown or unsupported OS: $ID"
  ;;
esac

exit 0

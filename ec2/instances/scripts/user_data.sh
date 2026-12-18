#!/bin/bash
sudo adduser automation --disabled-password --gecos ""
sudo usermod -aG sudo automation
sudo -u automation mkdir /home/automation/.ssh
sudo -u automation touch /home/automation/.ssh/authorized_keys
echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPedFFHSOxvgavdOpvzk5xgZmMW7z6fuiS0gSo37+/2T automation-2026-12" | sudo tee -a /home/automation/.ssh/authorized_keys
sudo chown -R automation:automation /home/automation/.ssh
sudo chmod 700 /home/automation/.ssh
sudo chmod 600 /home/automation/.ssh/authorized_keys
echo "automation ALL=(ALL) NOPASSWD:ALL" | sudo tee -a /etc/sudoers.d/automation

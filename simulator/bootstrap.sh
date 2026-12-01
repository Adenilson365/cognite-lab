#!/bin/bash

sudo apt update

sudo apt install -y \
    python3 \
    python3-pip \
    python3-venv

sudo useradd \
    --system \
    --no-create-home \
    --shell /usr/sbin/nologin \
    opcua

sudo mkdir -p /opt/opc-simulator

sudo chown opcua:opcua /opt/opc-simulator

sudo -u opcua python3 -m venv /opt/opc-simulator/.venv
sudo -u opcua /opt/opc-simulator/.venv/bin/pip install asyncua
/opt/opc-simulator/.venv/bin/pip show asyncua

/opt/opc-simulator/.venv/bin/pip freeze > requirements.txt

# Instalar o service opc-simulator
sudo cp \
    /vagrant/opc-server/opc-simulator.service \
    /etc/systemd/system/

sudo systemctl daemon-reload

sudo systemctl enable --now opc-simulator

# Liberar firewall
sudo ufw allow \
    from 192.168.56.0/24 \
    to 192.168.56.150 \
    port 4840 \
    proto tcp


# Executar opc-client

/opt/opc-simulator/.venv/bin/python \
    /vagrant/opc-server/client.py
#!/bin/bash

# Encerra o script imediatamente se ocorrer algum erro
set -e

# Configurações personalizáveis
SWAPFILE_PATH="/swapfile"
SWAPFILE_SIZE="2G" # Altere aqui se desejar outro tamanho (ex: 4G)

# Verifica se está sendo executado como root
if [[ $EUID -ne 0 ]]; then
   echo "Erro: Este script precisa ser executado como root (use sudo)."
   exit 1
fi

echo "=== 1. Configurando o ZRAM (Prioridade Alta) ==="
apt-get update -qq
apt-get install -y systemd-zram-generator

cat <<EOF > /etc/systemd/zram-generator.conf
[zram0]
zram-size = ram / 2
compression-algorithm = zstd
swap-priority = 100
EOF

systemctl daemon-reload
systemctl start /dev/zram0
echo "ZRAM configurado e ativado com sucesso!"

echo ""
echo "=== 2. Configurando o Swapfile de Reserva (Prioridade Baixa) ==="
if [ -f "$SWAPFILE_PATH" ]; then
    echo "Aviso: O arquivo $SWAPFILE_PATH já existe. Pulando a criação para evitar sobrescrita."
else
    # Tenta usar fallocate; se o sistema de arquivos (ex: Btrfs/XFS antigo) falhar, usa dd
    if ! fallocate -l "$SWAPFILE_SIZE" "$SWAPFILE_PATH" 2>/dev/null; then
        echo "fallocate não suportado, criando via dd (pode levar alguns segundos)..."
        SIZE_MB=$(echo "$SWAPFILE_SIZE" | sed 's/G/*1024/' | bc)
        dd if=/dev/zero of="$SWAPFILE_PATH" bs=1M count="$SIZE_MB" status=progress
    fi

    chmod 600 "$SWAPFILE_PATH"
    mkswap "$SWAPFILE_PATH"
    swapon -p 10 "$SWAPFILE_PATH"

    # Adiciona ao /etc/fstab apenas se ainda não estiver lá
    if ! grep -q "$SWAPFILE_PATH" /etc/fstab; then
        echo "$SWAPFILE_PATH none swap sw,pri=10 0 0" >> /etc/fstab
    fi
    echo "Swapfile de $SWAPFILE_SIZE criado e ativado com sucesso!"
fi

echo ""
echo "=== 3. Ajustando o Swappiness ==="
cat <<EOF > /etc/sysctl.d/99-swappiness.conf
vm.swappiness=80
EOF
sysctl --system -q

echo ""
echo "=== Configuração Concluída! Resumo Atual do Swap ==="
swapon --show


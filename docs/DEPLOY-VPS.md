# Menjalankan WhatsApp MCP di VPS

Panduan ini memasang **bridge WhatsApp** sebagai service yang selalu menyala di VPS, lalu menyambungkannya ke Claude supaya Claude (termasuk Claude duet lewat sesi Claude Code) bisa membaca, meringkas, dan membalas pesan.

```
WhatsApp  ⇄  whatsapp-bridge (systemd, 24 jam)  →  store/messages.db
                     ↑ REST API 127.0.0.1:8080          ↑ dibaca
                     └──────────  whatsapp-mcp-server (dijalankan oleh Claude Code)
```

## 1. Kebutuhan

- VPS Linux, misalnya **Ubuntu 22.04/24.04** atau **Debian 12**, minimal **1 GB RAM** dan 5 GB disk.
- Akses SSH dengan user biasa yang bisa `sudo`.
- HP dengan WhatsApp untuk scan QR satu kali.

> **Penting soal akun.** Bridge memakai protokol WhatsApp Web lewat library tidak resmi (whatsmeow), bukan WhatsApp Business API resmi. Pakai dengan wajar: jangan kirim pesan massal atau spam, karena akun bisa diblokir WhatsApp.

## 2. Pasang dependensi

```bash
sudo apt update
sudo apt install -y git build-essential ffmpeg curl

# Go: whatsmeow versi terbaru butuh Go 1.26 atau lebih baru.
# Ambil versi terbaru untuk linux-amd64 dari https://go.dev/dl/
curl -LO https://go.dev/dl/go1.26.0.linux-amd64.tar.gz
sudo rm -rf /usr/local/go && sudo tar -C /usr/local -xzf go1.26.0.linux-amd64.tar.gz
echo 'export PATH=$PATH:/usr/local/go/bin' >> ~/.bashrc && source ~/.bashrc
go version

# uv (untuk menjalankan MCP server Python)
curl -LsSf https://astral.sh/uv/install.sh | sh
source ~/.bashrc
```

Ganti `go1.26.0` dengan versi terbaru yang ada di go.dev/dl, dan pakai `arm64` kalau VPS kamu ARM.

## 3. Ambil kode dan pasang service

```bash
git clone https://github.com/raaahl15/WhatsappBusinesbot.git
cd WhatsappBusinesbot
sudo ./deploy/install.sh
```

Script ini:

- membuat user sistem `whatsapp`;
- menyalin kode ke `/opt/whatsapp-mcp` tanpa menimpa folder `store/` yang sudah ada;
- mem-build bridge, lalu memasang dan menyalakan service `whatsapp-bridge`.

Script yang sama dipakai untuk **update**: `git pull`, lalu `sudo ./deploy/install.sh` lagi.

## 4. Login: scan QR

Saat pertama kali jalan, bridge menampilkan kode QR di log:

```bash
sudo journalctl -u whatsapp-bridge -f
```

Di HP, buka **WhatsApp → Setelan → Perangkat tertaut → Tautkan perangkat**, lalu scan QR di terminal.

Kalau QR di terminal susah di-scan, gambar PNG-nya juga tersimpan di VPS. Salin ke laptop lalu buka:

```bash
# jalankan di laptop
scp user@IP-VPS:/opt/whatsapp-mcp/whatsapp-bridge/store/qr.png .
```

QR berganti setiap sekitar 20 detik. Kalau belum di-scan dalam 3 menit, bridge berhenti lalu otomatis menyala lagi dengan QR baru.

Login berhasil kalau log menampilkan `Successfully paired` lalu `Connected to WhatsApp`. Sinkronisasi riwayat chat butuh beberapa menit. Setelah itu hapus gambar QR-nya:

```bash
sudo rm -f /opt/whatsapp-mcp/whatsapp-bridge/store/qr.png
```

## 5. Izinkan user kamu membaca database

MCP server dijalankan oleh user login kamu, jadi user itu perlu masuk grup `whatsapp`:

```bash
sudo usermod -aG whatsapp $USER
# logout lalu login SSH lagi supaya grupnya berlaku
```

Cek apakah sudah bisa dibaca:

```bash
ls -l /opt/whatsapp-mcp/whatsapp-bridge/store/
```

## 6. Sambungkan ke Claude

### Claude Code di VPS (disarankan)

Pasang Claude Code di VPS (lihat https://code.claude.com/docs), lalu daftarkan MCP server WhatsApp:

```bash
claude mcp add whatsapp -- uv --directory /opt/whatsapp-mcp/whatsapp-mcp-server run main.py
```

Uji dengan menjalankan `claude` lalu tanyakan misalnya: "ringkas chat WhatsApp terbaru".

Supaya sesi ini bisa dijangkau dari aplikasi Claude (termasuk dari Claude duet, seperti sesi cloud yang dipakai sebelumnya), jalankan Claude Code dengan **Remote Control** di dalam `tmux`, supaya tetap jalan setelah SSH ditutup:

```bash
sudo apt install -y tmux
tmux new -s claude
cd ~/WhatsappBusinesbot
claude remote-control
# lepas dari tmux: Ctrl+B lalu D. Masuk lagi: tmux attach -t claude
```

Sesi itu lalu muncul di aplikasi Claude Code. Apakah Claude duet bisa mengirim permintaan ke sesi itu tergantung fitur Duet di akun kamu. Cek di aplikasinya.

### Claude Desktop di laptop

Claude Desktop menjalankan MCP server secara lokal lewat stdio. Ada dua pilihan:

- jalankan bridge di laptop saja, tanpa VPS, sesuai README; atau
- jalankan MCP server lewat SSH ke VPS, di `claude_desktop_config.json`:

```json
{
  "mcpServers": {
    "whatsapp": {
      "command": "ssh",
      "args": ["user@IP-VPS", "~/.local/bin/uv", "--directory", "/opt/whatsapp-mcp/whatsapp-mcp-server", "run", "main.py"]
    }
  }
}
```

Untuk cara SSH ini, login SSH ke VPS harus memakai **SSH key tanpa prompt password**.

## 7. Keamanan

- **REST API bridge hanya di `127.0.0.1:8080`.** API ini tidak punya autentikasi dan bisa mengirim pesan atas nama kamu. Jangan ubah `BRIDGE_ADDR` ke `0.0.0.0`, dan jangan buka port 8080 di firewall.
- **Firewall:** cukup buka SSH.
  ```bash
  sudo ufw allow OpenSSH && sudo ufw enable
  ```
- **Folder `store/` itu rahasia.** `whatsapp.db` berisi kunci login. Siapa pun yang mendapatkannya bisa memakai akun WhatsApp kamu. `messages.db` berisi semua chat. Jangan commit, jangan bagikan.
- Kalau VPS hilang atau dibobol, keluarkan perangkatnya dari HP: **WhatsApp → Perangkat tertaut → pilih perangkat → Keluar**.

## 8. Perawatan

| Keperluan | Perintah |
|---|---|
| Lihat log | `sudo journalctl -u whatsapp-bridge -f` |
| Restart | `sudo systemctl restart whatsapp-bridge` |
| Status | `systemctl status whatsapp-bridge` |
| Update kode | `git pull && sudo ./deploy/install.sh` |
| Backup | `sudo systemctl stop whatsapp-bridge && sudo tar czf ~/wa-store-backup.tgz -C /opt/whatsapp-mcp/whatsapp-bridge store && sudo systemctl start whatsapp-bridge` |
| Login ulang dari awal | `sudo systemctl stop whatsapp-bridge && sudo rm /opt/whatsapp-mcp/whatsapp-bridge/store/whatsapp.db && sudo systemctl start whatsapp-bridge`, lalu scan QR lagi |

Simpan file backup di tempat aman, karena isinya kunci login.

## 9. Masalah umum

- **`Client outdated (405)`**: WhatsApp menolak versi library yang terlalu lama. Update whatsmeow:
  ```bash
  cd ~/WhatsappBusinesbot/whatsapp-bridge
  go get go.mau.fi/whatsmeow@latest && go mod tidy
  cd .. && sudo ./deploy/install.sh
  ```
  Kalau build gagal setelah update, kemungkinan ada fungsi library yang berubah dan kodenya perlu disesuaikan.
- **Riwayat chat atau media tidak terunduh**: pastikan VPS bisa mengakses `*.whatsapp.net` dan `web.whatsapp.com`. Ini biasanya hanya jadi masalah kalau VPS memakai firewall keluar yang ketat.
- **`permission denied` saat MCP membaca database**: ulangi langkah 5 dan pastikan sudah login ulang.
- **Nama kontak berupa angka**: kontak itu belum punya nama tersimpan maupun nama profil. Namanya terisi otomatis setelah WhatsApp mengirimkannya.

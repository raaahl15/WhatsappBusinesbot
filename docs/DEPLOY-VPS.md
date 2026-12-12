# Menjalankan WhatsApp MCP di VPS

Panduan ini memasang **bridge WhatsApp** sebagai service yang selalu menyala di VPS, lalu menyambungkannya ke Claude supaya Claude (termasuk Claude duet lewat sesi Claude Code) bisa membaca, meringkas, dan membalas pesan.

```
WhatsApp  ⇄  whatsapp-bridge (systemd, 24 jam)  →  store/messages.db
                     ↑ REST API 127.0.0.1:8080          ↑ dibaca
                     └──────────  whatsapp-mcp-server (dijalankan oleh Claude Code)
```

> **Pakai Oracle Cloud gratis?** Langsung ke bagian [Oracle Cloud (gratis)](#oracle-cloud-gratis). Script otomatisnya mengerjakan langkah 2–5 sendiri.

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

## Oracle Cloud (gratis)

Oracle Cloud punya paket **Always Free** yang gratis permanen. Syarat dan kuotanya bisa berubah, jadi cek halaman Always Free Oracle saat mendaftar. Script `deploy/oracle-cloud-init.sh` menginstal semuanya otomatis saat server pertama kali menyala.

### A. Daftar akun

1. Daftar di **https://signup.cloud.oracle.com**. Kamu perlu email, nomor HP, dan kartu kredit atau debit untuk verifikasi. Paket Always Free tidak menagih.
2. Pilih **Home Region** yang dekat: **Indonesia North (Batam)** kalau ada di daftar, atau **Singapore**. Home Region **tidak bisa diganti** setelah mendaftar, dan server gratis hanya bisa dibuat di region ini.
   - Pastikan dulu region yang dipilih menyediakan resource Always Free, terutama Ampere A1.
   - Batam hanya punya satu availability domain. Kalau server A1 sering *Out of capacity*, tidak ada availability domain lain untuk dicoba, jadi harus menunggu.

### B. Buat server

1. Buka **Menu ☰ → Compute → Instances → Create instance**.
2. **Image:** klik *Change image* lalu pilih **Canonical Ubuntu 24.04**. Script ini mengasumsikan Ubuntu dengan user `ubuntu`.
3. **Shape:** klik *Change shape* lalu pilih **Ampere → VM.Standard.A1.Flex**, misalnya 2 OCPU dan 12 GB RAM. Pastikan ada label *Always Free-eligible*.
   - Kalau muncul *Out of capacity*, coba *Availability Domain* lain atau coba lagi beberapa jam kemudian.
   - Alternatifnya **VM.Standard.E2.1.Micro** (AMD, 1 GB RAM). Cukup untuk bridge, dan script otomatis menambah swap 2 GB, tapi berat kalau ditambah Claude Code.
4. **Networking:** biarkan default, dengan VCN baru dan subnet publik. Pastikan *Assign a public IPv4 address* menyala.
5. **SSH keys:** pilih *Generate a key pair for me*, lalu **unduh private key-nya** (file `.key`). Tanpa file ini kamu tidak bisa masuk ke server.
6. Buka **Show advanced options → Management → Initialization script → Paste cloud-init script**, lalu tempel **seluruh isi** `deploy/oracle-cloud-init.sh` dari repo ini.
7. Klik **Create**. Tunggu sampai statusnya *Running*, lalu catat **Public IP address**-nya.

Server **tidak perlu port apa pun selain SSH (22)**, dan port 22 sudah terbuka secara default. Jangan buka port 8080.

### C. Tunggu instalasi selesai

Dari laptop, dengan key yang tadi diunduh:

```bash
chmod 600 ~/Downloads/ssh-key-*.key
ssh -i ~/Downloads/ssh-key-*.key ubuntu@IP-SERVER
sudo tail -f /var/log/whatsapp-setup.log
```

Tunggu sampai muncul `WHATSAPP SETUP DONE`. Biasanya 5–10 menit, lebih lama di E2 Micro. Keluar dengan `Ctrl+C`.

Kalau log berhenti dengan error, jalankan lagi bagian yang gagal secara manual mengikuti langkah 2–3 di atas, atau kirim isi lognya ke Claude untuk dibantu.

### D. Scan QR dan sambungkan Claude

1. **Scan QR:** ikuti langkah 4 di atas (`sudo journalctl -u whatsapp-bridge -f`).
2. **Logout lalu login SSH lagi**, supaya user `ubuntu` masuk grup `whatsapp`. Script sudah menambahkannya.
3. **Sambungkan Claude:** ikuti langkah 6 di atas. Repo sudah ada di `~/WhatsappBusinesbot`.

### Catatan Oracle

- **Server gratis yang menganggur bisa diambil kembali.** Oracle bisa menghentikan instance Always Free yang pemakaian CPU, jaringan, dan memorinya sangat rendah dalam waktu lama. Bridge WhatsApp tergolong sangat ringan. Kalau server kamu dihentikan, nyalakan lagi dari console. Data di boot volume tetap ada selama volume-nya tidak dihapus. Sebagian orang meng-upgrade akun ke *Pay As You Go* supaya aturan ini tidak berlaku, dan resource Always Free tetap tidak ditagih. Tapi resource lain yang ikut terpakai bisa ditagih, jadi pantau *Billing*.
- **Firewall di dalam Ubuntu Oracle** (iptables) sudah memblokir semua port masuk kecuali SSH. Itu sesuai kebutuhan, jadi tidak perlu diubah.
- **Backup** folder `store/` secara berkala (lihat bagian Perawatan). Kalau instance terhapus, kamu cukup scan QR ulang, tapi riwayat yang sudah tersimpan hilang.

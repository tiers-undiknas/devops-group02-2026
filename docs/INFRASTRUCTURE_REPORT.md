# Laporan rekayasa infrastruktur Order Processing Engine

**DevOps (MK40) · Pertemuan 11 · Lab 6 · Kelompok 02**

Program Studi Teknologi Informasi, Universitas Pendidikan Nasional · Praktikum 15 Desember 2026 · Verifikasi lanjutan 16 Desember 2026

- I Made Dedy Wanditya (42430042)
- I Putu Rizky Andika (42630034)
- Gede Troy Wiswama Bhareswara (42430052)
- Salsabila Nur Shafa (42430040)

[Repositori Kelompok 02](https://github.com/tiers-undiknas/devops-group02-2026)

## 1. Arsitektur Order Processing Engine

Kelompok 02 menjalankan aplikasi pemrosesan pesanan pada satu mesin virtual (VM) Google Compute Engine. Tujuan praktikum ini adalah menyiapkan lingkungan yang dapat dibuat kembali dari kode, menjaga data pesanan saat VM diganti, serta memeriksa apakah konfigurasi tetap konsisten ketika dijalankan ulang.

VM `group02-ope-dev-vm` menggunakan Ubuntu 24.04 LTS, tipe `e2-medium`, dan zona `us-central1-f`. Kami menempatkan VM pada jaringan privat khusus dengan subnet `10.20.0.0/24`. Disk sistem berkapasitas 20 GB dan disk data PostgreSQL berkapasitas 10 GB.

```mermaid
flowchart TD
    Web["Pengguna"] -->|"HTTP 80"| FW["Firewall VPC"]
    Op["Operator"] -->|"SSH 22 dari satu IP"| FW
    subgraph VM["VM Ubuntu 24.04 · subnet 10.20.0.0/24"]
        FW --> UFW["UFW"]
        UFW -->|"22"| SSH["OpenSSH"]
        UFW -->|"80"| FE["Frontend Nginx"]
        FE -->|"API dan healthz"| API["API · 3000"]
        API --> DB["PostgreSQL · 5432"]
        API --> Cache["Redis · 6379"]
        Worker["Worker"] --> Cache
        Worker --> DB
    end
    DB --> Disk["Disk data 10 GB · /srv/ope-pg"]
```

### 1.1 Aliran permintaan dan pekerjaan latar belakang

Nginx menyajikan antarmuka web dan meneruskan permintaan ke `/api/` serta `/healthz/` menuju API. API menyimpan pesanan di PostgreSQL dan menggunakan Redis untuk antrean. Worker mengambil pekerjaan dari antrean, memprosesnya, lalu memperbarui data pesanan. Klien cukup mengakses satu alamat web.

### 1.2 Batas ketersediaan

Pemisahan disk memudahkan pemulihan data saat VM perlu diganti. Namun, kelima layanan masih bergantung pada satu VM. Jika VM berhenti, pemrosesan pesanan ikut terhenti. Tim tetap memerlukan cadangan basis data untuk memulihkan transaksi yang terhapus atau rusak.

## 2. Provisi dan pengamanan server

### 2.1 Pembagian tanggung jawab

Terraform mengatur sumber daya Google Cloud. Setelah alamat VM tersedia, Terraform membentuk `inventory.ini` dari templat lokal. Ansible membaca inventaris tersebut untuk mengatur sistem operasi dan menjalankan aplikasi pada host `ope` di grup `target_servers`.

| Tahap | Komponen yang dikelola | Cara verifikasi |
| --- | --- | --- |
| Terraform | VPC, subnet, dua aturan firewall, VM, disk data, dan inventaris lokal. | Periksa rencana, daftar state, dan status VM di Google Cloud. |
| Ansible | Akun deploy, kebijakan SSH, UFW, pemasangan disk, Docker, dan konfigurasi aplikasi. | Uji koneksi baru, ulangi playbook, lalu periksa kontainer dan respons API. |

### 2.2 Hasil penerapan Terraform

Konfigurasi membatasi lingkungan pada `dev`, `staging`, atau `prod` dan alamat administrator pada satu IPv4 dengan prefiks `/32`. Validasi berhasil. Terraform membuat enam sumber daya di Google Cloud dan satu berkas inventaris lokal berizin `0600`. Google Cloud CLI melaporkan status VM `RUNNING`.

```text
Success! The configuration is valid.
Plan: 7 to add, 0 to change, 0 to destroy.
Apply complete! Resources: 7 added, 0 changed, 0 destroyed.
```

Git mengabaikan state, variabel lokal, inventaris, dan kunci privat. Berkas `.terraform.lock.hcl` menjaga konsistensi versi penyedia.

### 2.3 Akses operator dan aturan jaringan

Setelah verifikasi kunci host, modul ping Ansible mengembalikan `pong`. Peran `security_hardening` membuat akun `deploy` dan menguji koneksi baru sebelum membatasi SSH. Handler memuat ulang layanan hanya jika konfigurasi berubah.

```text
permitrootlogin no                 pubkeyauthentication yes
passwordauthentication no          kbdinteractiveauthentication no
authenticationmethods publickey
```

UFW menolak koneksi masuk secara bawaan dan membatasi port 22 ke satu alamat administrator. Sebelum UFW diaktifkan, pergantian jaringan operator sempat memutus akses SSH karena alamat publik baru berbeda dari `admin_cidr`. Kami memperbarui CIDR sumber di Terraform, menguji ulang SSH dengan kunci publik, lalu memeriksa bahwa UFW mengizinkan alamat operator yang sama.

## 3. Penyimpanan dan penerapan aplikasi

### 3.1 Menyiapkan disk PostgreSQL

Sebelum menginisialisasi disk, kami mencocokkan identitas perangkat di Google Cloud dengan keluaran `lsblk`. Tautan `google-postgres-data` mengarah ke `sdb` berkapasitas 10 GB. Disk sistem `sda` memiliki partisi yang terpasang pada direktori akar.

```text
sda  disk  20G
sdb  disk  10G
/dev/disk/by-id/google-postgres-data -> ../../sdb
```

Peran `ope_runtime` memeriksa partisi, titik pemasangan, dan tanda tangan sistem berkas sebelum menyiapkan ext4. Inisialisasi hanya diizinkan pada disk baru. Setelah volume terpasang di `/srv/ope-pg`, Compose memetakan subdirektori `db` ke `/var/lib/postgresql/data` di kontainer PostgreSQL.

### 3.2 Konfigurasi Docker dan rahasia aplikasi

Ansible memasang Docker Engine dan Compose, menambahkan akun deploy ke grup Docker, serta membatasi log setiap kontainer hingga tiga berkas berukuran 10 MB per berkas. Ansible Vault menyimpan nilai sensitif. Templat Jinja2 membentuk berkas `.env` pada VM dengan pemilik deploy dan izin `0600`. Tugas ini menyembunyikan keluaran dan menonaktifkan tampilan selisih berkas.

### 3.3 Kendala pengunduhan image

Pada penerapan awal, GitHub Container Registry (GHCR) menolak permintaan untuk mengunduh image frontend. Ansible mencatat satu kegagalan pada tahap menjalankan lima layanan.

```text
Error when processing frontend: error from registry: unauthorized
PLAY RECAP  ope  ok=18  changed=10  unreachable=0  failed=1
```

Kami melakukan autentikasi sementara di VM, mengunduh `ope-frontend:1.0.1` dan `ope-backend:1.0.1`, lalu keluar dari GHCR. Pada percobaan berikutnya, Compose memakai image lokal. VM baru tetap memerlukan akses baca ke registry apabila image belum tersedia.

## 4. Pemeriksaan lima layanan

### 4.1 Penerapan ulang dan migrasi basis data

Setelah kedua image tersedia, kami menjalankan ulang peran aplikasi tanpa mengaktifkan inisialisasi disk. Ansible mencatat satu perubahan pada tugas menjalankan lima layanan. Pemeriksaan migrasi dan kesiapan API melalui Nginx berhasil.

```text
TASK [ope_runtime : Periksa kedua tabel dan versi migrasi yang diterapkan]
ok: [ope]
TASK [ope_runtime : Periksa kesiapan API melalui Nginx]
ok: [ope]
PLAY RECAP  ope  ok=16  changed=1  unreachable=0  failed=0  skipped=4
```

Kueri pada `check.yml` mensyaratkan tabel `public.orders` dan `public.order_events` tersedia serta dua versi migrasi tercatat dalam `schema_migrations`. Tugas Ansible hanya berhasil jika kueri keluar tanpa galat dan menghasilkan hitungan dua.

### 4.2 Status kontainer, disk, dan API

Perintah `docker ps -a` menunjukkan kelima kontainer berstatus `healthy`. Hanya frontend yang memetakan port 80 ke host. Port 3000, 5432, dan 6379 tetap berada pada jaringan internal. Aturan firewall mengizinkan port 443, tetapi pengujian ini menggunakan HTTP.

```text
NAMES              STATUS                    PORTS
ope02-api-1        Up 50 seconds (healthy)   3000/tcp
ope02-worker-1     Up 50 seconds (healthy)   3000/tcp
ope02-redis-1      Up 56 seconds (healthy)   6379/tcp
ope02-postgres-1   Up 56 seconds (healthy)   5432/tcp
ope02-frontend-1   Up 56 seconds (healthy)   0.0.0.0:80->80/tcp, [::]:80->80/tcp

TARGET        SOURCE     FSTYPE  OPTIONS
/srv/ope-pg   /dev/sdb   ext4    rw,relatime

GET http://127.0.0.1/healthz/ready
{"status":"READY","timestamp":"2026-12-15T15:06:26.956Z","dependencies":{"database":{"status":"UP","latencyMs":2},"redis":{"status":"UP","latencyMs":2}}}
HTTP 200
```

Pada 15 Desember 2026 pukul 23.06 WITA, permintaan ke `/healthz/ready` dari dalam VM menghasilkan HTTP 200 dan status `READY`. PostgreSQL dan Redis masing-masing melaporkan status `UP` dengan latensi 2 milidetik. Hasil ini menunjukkan bahwa API dapat menjangkau kedua dependensi saat pemeriksaan berlangsung.

## 5. Pengujian idempotensi Ansible

### 5.1 Perbandingan hasil pada host yang sama

Kami menjalankan `site.yml` dua kali berturut-turut pada host `ope` dengan inventaris dan variabel yang sama, tanpa filter tag. Kedua peran sudah diterapkan sebelum pengujian. Karena itu, eksekusi lengkap pertama pun dapat menghasilkan nol perubahan.

```text
ansible-playbook site.yml --ask-vault-pass
```

| Lingkup eksekusi | ok | changed | unreachable | failed | skipped |
| --- | --- | --- | --- | --- | --- |
| Penyiapan akses | 6 | 3 | 0 | 0 | 0 |
| Pengulangan pengamanan | 18 | 0 | 0 | 0 | 0 |
| Penerapan ulang aplikasi | 16 | 1 | 0 | 0 | 4 |
| Playbook lengkap pertama | 34 | 0 | 0 | 0 | 4 |
| Playbook lengkap kedua | 34 | 0 | 0 | 0 | 4 |

### 5.2 Bukti dua eksekusi berturut-turut

```text
Eksekusi 1 · site.yml
PLAY RECAP
ope : ok=34 changed=0 unreachable=0 failed=0 skipped=4 rescued=0 ignored=0
```

```text
Eksekusi 2 · site.yml
PLAY RECAP
ope : ok=34 changed=0 unreachable=0 failed=0 skipped=4 rescued=0 ignored=0
```

**Uji idempotensi lulus.** Pada eksekusi kedua, Ansible mencatat `changed=0`, `failed=0`, dan `unreachable=0`. Konfigurasi server tetap konsisten. Pemeriksaan migrasi dan kesiapan API tetap berjalan dan keduanya berhasil.

Empat tugas pada `initialize.yml` dilewati karena `ope_init_disk` bernilai salah. Kondisi ini mencegah pengulangan tahap inisialisasi disk baru. Ansible tetap memeriksa pemasangan volume, konfigurasi aplikasi, dan status layanan.

## 6. Pemulihan drift dan perlindungan disk

### 6.1 Perubahan deskripsi firewall di luar Terraform

Setelah rencana awal menunjukkan konfigurasi yang sesuai, kami mengubah deskripsi aturan `group02-ope-dev-allow-web` melalui Google Cloud CLI. Nilai awal “Allow public HTTP and HTTPS traffic” kami ganti dengan “Uji drift Kelompok 02”. Port, target VM, alamat sumber, dan berkas `security.tf` tetap sama.

```text
# google_compute_firewall.web will be updated in-place
~ description = "Uji drift Kelompok 02" -> "Allow public HTTP and HTTPS traffic"

Plan: 0 to add, 1 to change, 0 to destroy.
```

Terraform mengusulkan pembaruan deskripsi pada aturan yang sama. Ringkasan `0 to add, 1 to change, 0 to destroy` menunjukkan bahwa VM dan disk tidak perlu diganti.

Kami menjalankan `terraform apply -no-color` untuk memulihkan deskripsi. Terraform memperbarui aturan firewall web dalam 13 detik. Sesudah itu, kami menjalankan `terraform plan -no-color` untuk memeriksa kembali kesesuaian infrastruktur.

```text
google_compute_firewall.web: Modifications complete after 13s
Apply complete! Resources: 0 added, 1 changed, 0 destroyed.

No changes. Your infrastructure matches the configuration.
```

**Uji pemulihan drift lulus.** Pada 15 Desember 2026 pukul 23.29 WITA, pemeriksaan terakhir menunjukkan bahwa konfigurasi aktual kembali sesuai dengan deklarasi HCL. Terraform mempertahankan VM dan disk tanpa membuat atau menghapus sumber daya.

### 6.2 Penolakan penghapusan disk PostgreSQL

Google Cloud melaporkan `autoDelete: false` pada disk data. Pengaturan ini mempertahankan disk ketika VM dihapus. Di sisi Terraform, aturan `prevent_destroy = true` pada `google_compute_disk.postgres` melindungi disk dari rencana penghapusan selama aturan tersebut tetap dideklarasikan.

Kami menjalankan `terraform plan -destroy -no-color` untuk memeriksa rencana penghapusan. Ringkasan memuat tujuh sasaran penghapusan, tetapi pemeriksaan siklus hidup menghentikan proses pada tahap perencanaan.

```text
Plan: 0 to add, 0 to change, 7 to destroy.

Error: Instance cannot be destroyed

  on main.tf line 44:
  44: resource "google_compute_disk" "postgres" {

Resource google_compute_disk.postgres has lifecycle.prevent_destroy set, but the plan calls for this
resource to be destroyed.
```

**Uji proteksi lulus.** Pesan penolakan menunjuk langsung ke disk PostgreSQL dan aturan `lifecycle.prevent_destroy`. Tidak ada perintah penghapusan yang dijalankan. Data dan konfigurasi perlindungan tetap dipertahankan.

## 7. Integrasi dan kolaborasi tim

### 7.1 Alur dari Terraform ke Ansible

Skrip [`infra/run.sh`](../infra/run.sh) membaca lokasi inventaris dan IP publik dari keluaran Terraform. Pemeriksaan awal memastikan inventaris memuat tepat satu host `ope`, pengguna `ubuntu`, dan IP yang sama dengan keluaran Terraform. Skrip kemudian memeriksa kunci host SSH dan koneksi Ansible.

Mode `configure` menjalankan `site.yml` untuk menerapkan konfigurasi. Mode `verify` memeriksa kondisi yang sudah ada tanpa menerapkan ulang konfigurasi. Keduanya memanggil `verify.yml` untuk memeriksa lima kontainer, pemetaan port, pemilik dan izin berkas `.env`, lalu memanggil `check_ready.py` untuk menguji API publik.

Pada PR #27, kami memperbaiki baris pertama `verify.yml` agar Ansible mengenali daftar play. Pemeriksa HTTP kini memakai pengaturan proksi sistem dan menilai respons awal tanpa mengikuti pengalihan. Kami menguji dua kondisi inventaris serta enam kondisi API. Pemeriksa menerima respons siap dan menolak HTTP 503, pengalihan HTTP 302, JSON tidak valid, Redis yang tidak tersedia, serta basis data yang tidak tersedia.

**Hasil verifikasi lanjutan.** Pada 16 Desember 2026 pukul 00.05 WITA, kami menguji komit `fb0fdb0` pada `main`. Pemeriksaan format Terraform, sintaks Bash, dan sintaks kedua playbook berhasil. Berikut ringkasan keluaran pemeriksaan inventaris, simulasi lokal, dan permintaan HTTP ke IP publik VM.

```text
playbook: site.yml
playbook: verify.yml
OK - satu host ope, IP sesuai, pengguna ubuntu
8 skenario lokal lulus
HTTP 200 | READY | database UP | redis UP
```

**Batas pengujian.** Bukti pada Bagian 4 dan 5 berasal dari eksekusi di VM pada 15 Desember. Pada pemeriksaan lanjutan, lingkungan pengujian membatasi soket lokal dan akses SSH. Kami dapat memastikan kesiapan API dari luar VM, tetapi belum dapat mengulang seluruh rangkaian `bash infra/run.sh verify` melalui SSH dalam sesi tersebut.

### 7.2 Kontribusi melalui pull request

Perubahan dikembangkan pada cabang fitur di [repositori Kelompok 02](https://github.com/tiers-undiknas/devops-group02-2026). Tautan pada tabel mengarah ke pembahasan dan berkas yang ditinjau untuk tiap bagian.

| Anggota | Kontribusi utama | Tinjauan |
| --- | --- | --- |
| I Made Dedy Wanditya | Terraform, jaringan, inventaris, dan pengujian VM. | [PR #25](https://github.com/tiers-undiknas/devops-group02-2026/pull/25) |
| I Putu Rizky Andika | Orkestrasi dan pemeriksaan kesiapan layanan. | [PR #27](https://github.com/tiers-undiknas/devops-group02-2026/pull/27) |
| Gede Troy Wiswama Bhareswara | Disk persisten, Docker, Vault, dan migrasi basis data. | [PR #28](https://github.com/tiers-undiknas/devops-group02-2026/pull/28) |
| Salsabila Nur Shafa | Akun deploy, pengamanan SSH, dan firewall UFW. | [PR #26](https://github.com/tiers-undiknas/devops-group02-2026/pull/26) |

Salsabila meninjau pemisahan berkas HCL, penggunaan VPC khusus, dan pengecualian kredensial dari Git pada PR #25. Cabang `main` mencatat empat hasil penggabungan secara berurutan.

| Urutan | Perubahan yang digabungkan | Komit di `main` |
| --- | --- | --- |
| 1 | #25 · Provisi Terraform | [`b973017`](https://github.com/tiers-undiknas/devops-group02-2026/commit/b973017d92697617bda073c7b0d87ba72540a99f) |
| 2 | #26 · Pengamanan Ubuntu | [`1753a80`](https://github.com/tiers-undiknas/devops-group02-2026/commit/1753a80576b564f52dcb384e7ce9f4e55e70dd14) |
| 3 | #28 · Docker, Vault, dan layanan OPE | [`a9da047`](https://github.com/tiers-undiknas/devops-group02-2026/commit/a9da047e54fcdc9f7491f54b00cf2332cde43de6) |
| 4 | #27 · Orkestrasi dan verifikasi | [`fb0fdb0`](https://github.com/tiers-undiknas/devops-group02-2026/commit/fb0fdb09708e1f236cee644f23536ef56e096426) |

### 7.3 Kesimpulan

Kelima kontainer berjalan sehat di VM hasil provisi. Migrasi berhasil dan API merespons HTTP 200 melalui Nginx. Ketiga uji wajib lulus. Kedua eksekusi lengkap Ansible menghasilkan nol perubahan. Terraform memulihkan deskripsi firewall dan menolak rencana penghapusan disk PostgreSQL. Pemeriksaan publik setelah penggabungan kode mengonfirmasi bahwa API masih dapat menjangkau PostgreSQL dan Redis. Untuk mengulang penerapan pada VM baru, tim perlu menyediakan akses baca ke GHCR sebelum Compose mengambil image.

Pelaksanaan praktikum mengacu pada Modul 5, Lab 6 dan Panduan Tugas Pertemuan 11, bagian 2.1–2.6 serta 4–5.

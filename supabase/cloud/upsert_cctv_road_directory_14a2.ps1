$ErrorActionPreference = "Stop"

$projectUrl = "https://coniuymxbmntkzwxdfez.supabase.co"
$anonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImNvbml1eW14Ym1udGt6d3hkZmV6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzgwNDM0NjMsImV4cCI6MjA5MzYxOTQ2M30.4XDhSqlOQRzt0giVdQKA5Ic0EGyAhWLg0fXJ_VsK0m4"

function Read-PlainSecret([string]$prompt) {
  $sec = Read-Host -Prompt $prompt -AsSecureString
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
  try {
    return [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
  } finally {
    if ($bstr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
  }
}

$adminEmail = Read-Host -Prompt "Masukkan Email Admin blastsafe-app"
$adminPass = Read-PlainSecret "Masukkan Password Admin blastsafe-app"

Write-Host "1/4 Login Admin ke Supabase Cloud..."
$admLogin = Invoke-RestMethod -Method Post -Uri "$projectUrl/auth/v1/token?grant_type=password" `
  -Headers @{ "apikey" = $anonKey } -ContentType "application/json" `
  -Body (@{ email = $adminEmail; password = $adminPass } | ConvertTo-Json)
$admJwt = $admLogin.access_token
if (-not $admJwt) { throw "Login Admin gagal." }

$admHeaders = @{
  "apikey" = $anonKey
  "Authorization" = "Bearer $admJwt"
  "Content-Type" = "application/json"
  "Prefer" = "return=representation"
}

Write-Host "2/4 Mengambil daftar CCTV existing (mempertahankan ID 22 Jembatan Millenial)..."
$existing = Invoke-RestMethod -Method Get -Uri "$projectUrl/rest/v1/cctv_cameras?select=id,name,stream_url" -Headers $admHeaders
Write-Host "  -> Existing rows: $($existing.Count)"

$nowUtc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
$portalListUrl = "https://seribuwajah.bandarlampungkota.go.id/list"

$cameras = @(
  # 9 kamera disetujui sebelumnya
  @{
    source_id = 190
    district_id = "18.71.01"
    name = "FLYOVER MALL BOEMI KEDATON"
    address = "Jl Za Pagar Alam, Kel. Kedaton, Kec. Kedaton"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 190) — Koridor arteri Jl. ZA Pagar Alam & akses menuju shelter GSG Teknokra. Catatan: probe stream langsung mengembalikan HTTP 525 (gagal handshake TLS server stream), buka portal resmi untuk pemantauan."
    lat = -5.382344
    lng = 105.258729
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_190/index.m3u8"
  },
  @{
    source_id = 271
    district_id = "18.71.19"
    name = "JEMBATAN MASUK PULAU PASARAN"
    address = "Jl. Pulau Pasaran (Jembatan Pulau Pasaran), Kel. Kota Karang, Kec. Teluk Betung Timur"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 271) — Akses jembatan penghubung Pulau Pasaran (area pesisir rawan pasang/rob). Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.46222025
    lng = 105.26479701
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_271/index.m3u8"
  },
  @{
    source_id = 237
    district_id = "18.71.04"
    name = "PERTIGAAN YOS SUDARSO - MOCHAMMAD SALIM"
    address = "Kelurahan Waylunik, Kec. Panjang"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 237) — Persimpangan jalur utama Panjang & akses menuju Titik Evakuasi Srengsem. Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.452438
    lng = 105.30714
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_237/index.m3u8"
  },
  @{
    source_id = 301
    district_id = "18.71.15"
    name = "PERTIGAAN KIMAJA URIP (PTZ)"
    address = "Simpang Jl. Ki Maja - Jl. Urip Sumoharjo, Kel. Gunung Sulah, Kec. Way Halim"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 301) — Simpul persimpangan arteri Way Halim–Kedaton & akses evakuasi menuju GSG Teknokra. Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.38648239
    lng = 105.26687355
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_301/index.m3u8"
  },
  @{
    source_id = 300
    district_id = "18.71.18"
    name = "JL PANGERAN ANTASARI 2"
    address = "Jl. Pangeran Antasari, Kel. Kedamaian, Kec. Kedamaian"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 300) — Koridor utama Jl. Pangeran Antasari yang rawan genangan saat hujan deras. Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.40771519
    lng = 105.2737859
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_300/index.m3u8"
  },
  @{
    source_id = 333
    district_id = "18.71.06"
    name = "Pertigaan RS Abdoel Moeloek"
    address = "Jl. Teuku Umar Pertigaan RS Abdoel Moeloek, Kel. Pasir Gintung, Kec. Tanjung Karang Pusat"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 333) — Persimpangan utama Jl. Teuku Umar arah Kedaton & akses fasilitas kesehatan rujukan. Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.4030517
    lng = 105.2603683
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_333/index.m3u8"
  },
  @{
    source_id = 282
    district_id = "18.71.17"
    name = "PEREMPATAN JL. JENDRAL SUDIRMAN"
    address = "Jl. Jend. Sudirman (Depan Puskesmas Satelite), Kel. Enggal, Kec. Enggal"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 282) — Perempatan jalan protokol pusat kota Bandar Lampung. Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.4227565
    lng = 105.26962412
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_282/index.m3u8"
  },
  @{
    source_id = 247
    district_id = "18.71.03"
    name = "PERTIGAAN SISINGAMANGARAJA"
    address = "Jl Imam Bonjol Depan A&W, Kel. Gedong Air, Kec. Tanjung Karang Barat"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 247) — Persimpangan utama Jl. Imam Bonjol–Sisingamangaraja penghubung Tanjung Karang Barat–Kemiling. Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.399637
    lng = 105.24495
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_247/index.m3u8"
  },
  @{
    source_id = 324
    district_id = "18.71.13"
    name = "PERTIGAAN RADEN IMBA KUSUMA (ARAH SULTAN BADARUDIN)"
    address = "Pertigaan Raden Imba Kusuma, Kel. Sumber Rejo, Kec. Kemiling"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 324) — Koridor jalan utama Kemiling menuju jalur evakuasi dataran tinggi. Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.4085067
    lng = 105.2222928
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_324/index.m3u8"
  },
  # 6 kamera tambahan Jalan Protokol (Antasari 1 + persimpangan utama & jalan rawan genangan)
  @{
    source_id = 299
    district_id = "18.71.18"
    name = "JL PANGERAN ANTASARI 1"
    address = "Jl. Pangeran Antasari, Kel. Kedamaian, Kec. Kedamaian"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 299) — Koridor Jl. Pangeran Antasari sisi barat yang rawan genangan saat hujan intensitas tinggi. Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.40771301
    lng = 105.27351369
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_299/index.m3u8"
  },
  @{
    source_id = 340
    district_id = "18.71.15"
    name = "JL. SULTAN AGUNG - PKOR WAYHALIM"
    address = "Perempatan PKOR Wayhalim, Kel. Way Halim Permai, Kec. Way Halim"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 340) — Perempatan arteri utama Jl. Sultan Agung–PKOR Way Halim yang padat lalu lintas & rawan genangan. Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.3826781
    lng = 105.2781031
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_340/index.m3u8"
  },
  @{
    source_id = 31
    district_id = "18.71.06"
    name = "TUGU ADIPURA 1 (PTZ)"
    address = "Jl. Diponegoro (Tugu Adipura), Kel. Gotong Royong, Kec. Tanjung Karang Pusat"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 31) — Bundaran utama pusat kota Bandar Lampung (pertemuan Jl. Diponegoro, Jl. Ahmad Yani, Jl. Sudirman). Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.4226025
    lng = 105.25803339
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_31/index.m3u8"
  },
  @{
    source_id = 295
    district_id = "18.71.06"
    name = "TUGU JUANG LAMPU MERAH  (PTZ)"
    address = "Simpang Tanjungkarang (Lampu merah Tugu Juang), Kel. Palapa, Kec. Tanjung Karang Pusat"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 295) — Simpang utama Tanjung Karang (Jl. Kartini–Raden Intan–Teuku Umar). Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.4091188
    lng = 105.25723295
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_295/index.m3u8"
  },
  @{
    source_id = 239
    district_id = "18.71.04"
    name = "JL LINTAS SUMATRA 1"
    address = "Jl Lintas Sumatra Depan Masjid Al Muhajirin, Kel. Pidada, Kec. Panjang"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 239) — Jalur utama Lintas Sumatra wilayah Panjang yang rawan genangan & padat kendaraan logistik. Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.484473
    lng = 105.326111
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_239/index.m3u8"
  },
  @{
    source_id = 323
    district_id = "18.71.19"
    name = "PERTIGAAN R.E MARTADINATA"
    address = "Pertigaan RE Martadinata, Kel. Keteguhan, Kec. Teluk Betung Timur"
    description = "CCTV Jalan Protokol (Seribu Wajah ID 323) — Persimpangan koridor pesisir Jl. Laksmana RE Martadinata (rawan banjir rob & jalur evakuasi pesisir). Catatan: probe stream langsung mengembalikan HTTP 525, buka portal resmi untuk pemantauan."
    lat = -5.45063514
    lng = 105.25918678
    stream_url = "https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_323/index.m3u8"
  }
)

Write-Host "3/4 Melakukan upsert idempoten 15 kamera Jalan Protokol..."
$inserted = 0
$updated = 0

foreach ($cam in $cameras) {
  $payload = @{
    district_id = $cam.district_id
    name = $cam.name
    address = $cam.address
    description = $cam.description
    lat = $cam.lat
    lng = $cam.lng
    stream_url = $cam.stream_url
    official_portal_url = $portalListUrl
    source_portal_url = $portalListUrl
    provider_name = "Diskominfo Bandar Lampung"
    stream_type = "hls"
    category = "jalan"
    is_active = $true
    health_status = "error"
    last_checked_at = $nowUtc
  } | ConvertTo-Json -Depth 5

  $match = $existing | Where-Object {
    ($_.stream_url -eq $cam.stream_url) -or
    ($_.name.Trim().ToLowerInvariant() -eq $cam.name.Trim().ToLowerInvariant())
  } | Select-Object -First 1

  if ($match) {
    $null = Invoke-RestMethod -Method Patch -Uri "$projectUrl/rest/v1/cctv_cameras?id=eq.$($match.id)" -Headers $admHeaders -Body $payload
    $updated++
    Write-Host "  [UPDATE] ID $($cam.source_id) -> $($cam.name) (uuid=$($match.id))"
  } else {
    $created = Invoke-RestMethod -Method Post -Uri "$projectUrl/rest/v1/cctv_cameras" -Headers $admHeaders -Body $payload
    $inserted++
    Write-Host "  [INSERT] ID $($cam.source_id) -> $($cam.name) (uuid=$($created[0].id))"
  }
}

Write-Host "4/4 Verifikasi hasil akhir public.cctv_cameras di Supabase Cloud..."
$final = Invoke-RestMethod -Method Get -Uri "$projectUrl/rest/v1/cctv_cameras?select=id,name,district_id,category,health_status,is_active,official_portal_url&order=name.asc" -Headers $admHeaders
Write-Host "Total kamera di Cloud: $($final.Count) (Inserted=$inserted, Updated=$updated)"
$final | Format-Table -AutoSize name, district_id, category, health_status, is_active | Out-String | Write-Host

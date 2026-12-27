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

Write-Host "2/4 Menghapus 4 shelter dummy/percobaan exact ID..."
$dummyIds = @(
  "shl_1798219443229", # GSG Teknokra (Jl. akjnnsjs)
  "1778090420472",     # Gedung Tua TK Al-Anwar (occupancy > capacity, dummy phone)
  "1778170351841",     # Lapangan PU Universitas Teknokrat Indonesia (koordinat tidak sesuai)
  "1778047528092"      # Titik Evakuasi Srengsem (nomor dummy 08362172)
)
foreach ($did in $dummyIds) {
  $null = Invoke-RestMethod -Method Delete -Uri "$projectUrl/rest/v1/shelter?id=eq.$did" -Headers $admHeaders
  Write-Host "  [DELETE] $did"
}

Write-Host "3/4 Upsert 6 kandidat lokasi nyata Bandar Lampung (status nonaktif/kandidat, kapasitas=0, tanpa GOR Saburai lama)..."
$realShelters = @(
  @{
    id = "shl_bpbd_prov_lampung"
    name = "Posko Utama BPBD Provinsi Lampung (Kandidat)"
    address = "Jl. Jenderal Gatot Subroto No. 44, Pahoman, Kec. Enggal, Bandar Lampung (Belum terverifikasi sebagai shelter pengungsian aktif)"
    district_id = "18.71.17"
    lat = -5.4307
    lng = 105.2742
    type = "Posko Darurat"
    phone = "0721240766"
    capacity = 0
    currentOccupancy = 0
    operational_status = "inactive"
    is_verified_active = $false
    image_url = $null
  },
  @{
    id = "shl_masjid_nurussalam_rajabasa"
    name = "Masjid Nurussalam Rajabasa (Kandidat)"
    address = "Jl. Kapten Abdul Haq, Kel. Rajabasa, Kec. Rajabasa, Bandar Lampung (Riwayat pengungsian situasional; belum terverifikasi aktif)"
    district_id = "18.71.10"
    lat = -5.3672
    lng = 105.2395
    type = "Tempat Ibadah"
    phone = "082180992105"
    capacity = 0
    currentOccupancy = 0
    operational_status = "inactive"
    is_verified_active = $false
    image_url = $null
  },
  @{
    id = "shl_masjid_baiturrahman_ts"
    name = "Masjid Baiturrahman Tanjung Senang (Kandidat)"
    address = "Jl. Tanjung Raya Permai No. 13 Blok R, Kel. Pematang Wangi, Kec. Tanjung Senang (Riwayat situasional; belum terverifikasi aktif)"
    district_id = "18.71.11"
    lat = -5.356349
    lng = 105.27976
    type = "Tempat Ibadah"
    phone = "082180992105"
    capacity = 0
    currentOccupancy = 0
    operational_status = "inactive"
    is_verified_active = $false
    image_url = $null
  },
  @{
    id = "shl_kec_panjang"
    name = "Kantor Kecamatan Panjang (Kandidat Posko)"
    address = "Jl. Laksamana Yos Sudarso No. 61, Panjang Selatan, Kec. Panjang (Belum terverifikasi sebagai shelter banjir aktif)"
    district_id = "18.71.04"
    lat = -5.4558
    lng = 105.3183
    type = "Kantor Kecamatan"
    phone = "082180992105"
    capacity = 0
    currentOccupancy = 0
    operational_status = "inactive"
    is_verified_active = $false
    image_url = $null
  },
  @{
    id = "shl_kec_sukarame"
    name = "Kantor Kecamatan Sukarame (Kandidat Posko)"
    address = "Perumahan Korpri Blok B6, Jl. Korpri Raya, Kec. Sukarame (Belum terverifikasi sebagai shelter banjir aktif)"
    district_id = "18.71.02"
    lat = -5.3928
    lng = 105.2900
    type = "Kantor Kecamatan"
    phone = "082180992105"
    capacity = 0
    currentOccupancy = 0
    operational_status = "inactive"
    is_verified_active = $false
    image_url = $null
  },
  @{
    id = "shl_pkor_wayhalim"
    name = "Kompleks PKOR Way Halim (Kandidat)"
    address = "Jl. Sumpah Pemuda / Jl. Sultan Agung, Way Halim, Bandar Lampung (Belum terverifikasi sebagai shelter aktif)"
    district_id = "18.71.15"
    lat = -5.3754895
    lng = 105.2780874
    type = "Fasilitas Publik"
    phone = "082180992105"
    capacity = 0
    currentOccupancy = 0
    operational_status = "inactive"
    is_verified_active = $false
    image_url = $null
  }
)

$existing = Invoke-RestMethod -Method Get -Uri "$projectUrl/rest/v1/shelter?select=id" -Headers $admHeaders
$existingIds = @($existing | ForEach-Object { $_.id })

foreach ($sh in $realShelters) {
  $body = $sh | ConvertTo-Json -Depth 4
  if ($existingIds -contains $sh.id) {
    $null = Invoke-RestMethod -Method Patch -Uri "$projectUrl/rest/v1/shelter?id=eq.$($sh.id)" -Headers $admHeaders -Body $body
    Write-Host "  [UPDATE] $($sh.name)"
  } else {
    $null = Invoke-RestMethod -Method Post -Uri "$projectUrl/rest/v1/shelter" -Headers $admHeaders -Body $body
    Write-Host "  [INSERT] $($sh.name)"
  }
}

Write-Host "4/4 Verifikasi jumlah shelter akhir di Cloud:"
$final = Invoke-RestMethod -Method Get -Uri "$projectUrl/rest/v1/shelter?select=id,name,district_id,type,capacity,currentOccupancy&order=name.asc" -Headers $admHeaders
$final | Format-Table -AutoSize | Out-String | Write-Host

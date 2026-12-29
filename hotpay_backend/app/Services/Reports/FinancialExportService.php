<?php

namespace App\Services\Reports;

use App\Models\Transaction;
use Carbon\CarbonImmutable;
use Illuminate\Support\Collection;

/**
 * Ekspor laporan keuangan transaksi (KF06) dalam format Excel (.xlsx) atau CSV (.csv).
 *
 * XLSX  : multi-sheet berwarna & rapi (Ringkasan, Transaksi, Rekap Harian/Bulanan, Rekap Menu, Rincian Item)
 *         dengan tanggal/jam asli Excel, format Rp, filter, freeze header, zebra, dan baris total berumus.
 * CSV   : satu tabel bersih (pemisah titik-koma agar langsung rapi di Excel Indonesia, UTF-8 BOM).
 *
 * Kedua format memakai data yang sama dari {@see buildDataset()}.
 */
class FinancialExportService
{
    private const DAYS = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'];
    private const MONTHS = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

    private const ORDER_STATUS = [
        'pending' => 'Menunggu Bayar',
        'paid' => 'Dibayar',
        'processing' => 'Diproses',
        'completed' => 'Selesai',
        'failed' => 'Gagal',
        'cancelled' => 'Dibatalkan',
        'expired' => 'Kedaluwarsa',
    ];

    // =========================================================================
    // DATA
    // =========================================================================

    /**
     * @return array{
     *   records: array<int, array<string, mixed>>,
     *   lines: array<int, array<string, mixed>>,
     *   meta: array<string, mixed>,
     *   summary: array<string, int|string>,
     *   filename_base: string
     * }
     */
    public function buildDataset(string $period = 'today', ?string $from = null, ?string $to = null, bool $paidOnly = true): array
    {
        $now = CarbonImmutable::now();

        [$start, $end, $label, $periodName] = match ($period) {
            'today', 'hari_ini' => [$now->startOfDay(), $now->endOfDay(), 'hari-ini', 'Hari Ini'],
            'week', 'minggu_ini' => [$now->startOfWeek(), $now->endOfWeek(), 'minggu-ini', 'Minggu Ini'],
            'month', 'bulan_ini' => [$now->startOfMonth(), $now->endOfMonth(), 'bulan-ini', 'Bulan Ini'],
            'year', 'tahun_ini' => [$now->startOfYear(), $now->endOfYear(), 'tahun-ini', 'Tahun Ini'],
            'custom' => [
                $from ? CarbonImmutable::parse($from)->startOfDay() : $now->startOfMonth(),
                $to ? CarbonImmutable::parse($to)->endOfDay() : $now->endOfDay(),
                'kustom',
                'Kustom',
            ],
            default => [null, null, 'semua', 'Semua Waktu'],
        };

        $query = Transaction::with(['items.product', 'items.slot', 'machine', 'payment', 'user'])
            ->when($paidOnly, fn ($q) => $q->whereIn('status', RevenueReport::PAID_STATUSES))
            ->when($start && $end, function ($q) use ($start, $end, $paidOnly) {
                $col = $paidOnly ? 'paid_at' : 'created_at';
                $q->whereBetween($col, [$start, $end]);
            })
            ->latest($paidOnly ? 'paid_at' : 'created_at');

        /** @var Collection<int, Transaction> $transactions */
        $transactions = $query->get();

        return $this->packDataset($transactions, [
            'period' => $period,
            'period_name' => $periodName,
            'start' => $start,
            'end' => $end,
            'generated_at' => $now,
            'paid_only' => $paidOnly,
            'filename_prefix' => 'laporan-keuangan-hotpay-' . $label,
        ]);
    }

    /**
     * Bangun dataset ekspor dari koleksi transaksi yang sudah difilter (termasuk unpaid/cancelled).
     *
     * @param  Collection<int, Transaction>  $transactions
     * @param  array<string, mixed>  $options
     * @return array<string, mixed>
     */
    public function packDataset(Collection $transactions, array $options = []): array
    {
        $now = $options['generated_at'] ?? CarbonImmutable::now();
        $paidOnly = (bool) ($options['paid_only'] ?? false);
        $period = (string) ($options['period'] ?? 'custom');
        $periodName = (string) ($options['period_name'] ?? 'Daftar Transaksi');
        $prefix = (string) ($options['filename_prefix'] ?? 'daftar-transaksi-hotpay');

        $records = [];
        $lines = [];
        $totalRevenue = 0;
        $totalPortions = 0;
        $paidCount = 0;
        $machines = [];

        foreach ($transactions->values() as $idx => $trx) {
            $qty = (int) $trx->items->sum('quantity');
            $amount = (int) round((float) $trx->total_amount);
            $isPaid = in_array($trx->status, RevenueReport::PAID_STATUSES, true);

            if ($isPaid) {
                $totalRevenue += $amount;
                $totalPortions += $qty;
                $paidCount++;
            }

            $menuText = $trx->items
                ->map(fn ($i) => ($i->product?->product_name ?? 'Menu') . ' x' . $i->quantity)
                ->implode(', ');

            $slotsText = $trx->items
                ->map(fn ($i) => $i->slot?->slot_code)
                ->filter()
                ->unique()
                ->implode(', ');

            $machineName = $trx->machine
                ? trim(($trx->machine->machine_code ?? '') . ' - ' . ($trx->machine->machine_name ?? ''), ' -')
                : '-';
            if ($trx->machine) {
                $machines[$trx->machine->machine_code ?? $machineName] = [
                    'name' => $machineName,
                    'location' => (string) ($trx->machine->location ?? ''),
                ];
            }

            $records[] = [
                'no' => $idx + 1,
                'code' => (string) $trx->order_code,
                'created' => $trx->created_at,
                'paid_at' => $trx->paid_at,
                'customer' => $trx->user?->full_name ?? 'Tamu',
                'machine' => $machineName,
                'location' => $trx->machine?->location ?? '-',
                'slots' => $slotsText !== '' ? $slotsText : '-',
                'menu' => $menuText !== '' ? $menuText : '-',
                'qty' => $qty,
                'method' => $trx->payment?->payment_method ?? 'QRIS',
                'reference' => $trx->payment?->gateway_reference ?? '-',
                'status' => (string) $trx->status,
                'pay_status' => (string) ($trx->payment?->status ?? 'pending'),
                'amount' => $amount,
                'is_paid' => $isPaid,
            ];

            foreach ($trx->items as $item) {
                $lines[] = [
                    'code' => (string) $trx->order_code,
                    'created' => $trx->created_at,
                    'paid_at' => $trx->paid_at,
                    'menu' => $item->product?->product_name ?? 'Menu',
                    'slot' => $item->slot?->slot_code ?? '-',
                    'qty' => (int) $item->quantity,
                    'unit_price' => (int) round((float) $item->unit_price),
                    'subtotal' => (int) round((float) $item->subtotal),
                    'status' => (string) $trx->status,
                    'is_paid' => $isPaid,
                ];
            }
        }

        $machineNames = implode(', ', array_map(fn ($m) => $m['name'], $machines));
        $machineLocs = implode(', ', array_filter(array_unique(array_map(fn ($m) => $m['location'], $machines))));

        return [
            'records' => $records,
            'lines' => $lines,
            'meta' => [
                'period' => $period,
                'period_name' => $periodName,
                'start' => $options['start'] ?? null,
                'end' => $options['end'] ?? null,
                'generated_at' => $now,
                'paid_only' => $paidOnly,
                'machines' => $machineNames !== '' ? $machineNames : '-',
                'locations' => $machineLocs !== '' ? $machineLocs : '-',
                'timezone' => (string) config('app.timezone', 'UTC'),
            ],
            'summary' => [
                'period' => $period,
                'transactions_count' => $transactions->count(),
                'paid_count' => $paidCount,
                'total_portions' => $totalPortions,
                'total_revenue' => $totalRevenue,
            ],
            'filename_base' => $prefix . '-' . $now->format('Ymd-His'),
        ];
    }

    // =========================================================================
    // CSV
    // =========================================================================

    /** @param array<string, mixed> $dataset hasil buildDataset() */
    public function toCsv(array $dataset): string
    {
        $records = $dataset['records'];
        $paidOnly = (bool) $dataset['meta']['paid_only'];

        $rows = [[
            'No', 'Kode Pesanan', 'Tanggal Pesan', 'Hari', 'Bulan', 'Tahun', 'Jam Pesan',
            'Tanggal Bayar', 'Jam Bayar', 'Pelanggan', 'Kios / Mesin', 'Lokasi', 'Slot',
            'Detail Menu', 'Jumlah Porsi', 'Metode Pembayaran', 'Referensi Gateway',
            'Status Pesanan', 'Status Pembayaran', 'Total (Rp)',
        ]];

        $sumQty = 0;
        $sumAmount = 0;
        foreach ($records as $r) {
            /** @var \DateTimeInterface|null $c */
            $c = $r['created'];
            /** @var \DateTimeInterface|null $p */
            $p = $r['paid_at'];
            $rows[] = [
                $r['no'],
                $r['code'],
                $c ? $c->format('Y-m-d') : '',
                $c ? self::DAYS[(int) $c->format('w')] : '',
                $c ? self::MONTHS[(int) $c->format('n') - 1] : '',
                $c ? (int) $c->format('Y') : '',
                $c ? $c->format('H:i:s') : '',
                $p ? $p->format('Y-m-d') : '',
                $p ? $p->format('H:i:s') : '',
                $this->safeText($r['customer']),
                $this->safeText($r['machine']),
                $this->safeText($r['location']),
                $this->safeText($r['slots']),
                $this->safeText($r['menu']),
                $r['qty'],
                $this->safeText($r['method']),
                $this->safeText($r['reference']),
                $this->orderStatusLabel($r['status']),
                $this->payStatusLabel($r['pay_status']),
                $r['amount'],
            ];
            if ($r['is_paid'] || !$paidOnly) {
                $sumQty += $r['qty'];
                $sumAmount += $r['amount'];
            }
        }

        $rows[] = [
            '', 'TOTAL', '', '', '', '', '', '', '', '', '', '', '',
            count($records) . ' transaksi', $sumQty, '', '', '', '', $sumAmount,
        ];

        $fh = fopen('php://temp', 'r+');
        fwrite($fh, "\xEF\xBB\xBF"); // UTF-8 BOM agar Excel membaca karakter dengan benar
        foreach ($rows as $row) {
            fputcsv($fh, $row, ';', '"', '');
        }
        rewind($fh);
        $csv = stream_get_contents($fh);
        fclose($fh);

        return $csv === false ? '' : $csv;
    }

    // =========================================================================
    // XLSX
    // =========================================================================

    /** @param array<string, mixed> $dataset hasil buildDataset() */
    public function toXlsx(array $dataset): string
    {
        $records = $dataset['records'];
        $lines = $dataset['lines'];
        $meta = $dataset['meta'];
        $paidOnly = (bool) $meta['paid_only'];

        $periodText = $this->periodText($meta);
        $subtitle = 'Periode: ' . $meta['period_name'] . '  •  ' . $periodText;

        // ---- agregasi (hanya transaksi yang sudah dibayar) ----
        $paid = array_values(array_filter($records, fn ($r) => $r['is_paid']));
        $totalRevenue = (int) array_sum(array_column($paid, 'amount'));
        $totalPortions = (int) array_sum(array_column($paid, 'qty'));
        $paidCount = count($paid);
        $biggest = $paid ? (int) max(array_column($paid, 'amount')) : 0;

        $byDay = [];
        foreach ($paid as $r) {
            $d = $r['paid_at'] ?? $r['created'];
            if (!$d) {
                continue;
            }
            $key = $d->format('Y-m-d');
            $byDay[$key] ??= ['trx' => 0, 'qty' => 0, 'rev' => 0, 'date' => $d];
            $byDay[$key]['trx']++;
            $byDay[$key]['qty'] += $r['qty'];
            $byDay[$key]['rev'] += $r['amount'];
        }
        ksort($byDay);

        $byMenu = [];
        foreach ($lines as $l) {
            if (!$l['is_paid']) {
                continue;
            }
            $m = $l['menu'];
            $byMenu[$m] ??= ['qty' => 0, 'rev' => 0, 'orders' => []];
            $byMenu[$m]['qty'] += $l['qty'];
            $byMenu[$m]['rev'] += $l['subtotal'];
            $byMenu[$m]['orders'][$l['code']] = true;
        }
        uasort($byMenu, fn ($a, $b) => $b['rev'] <=> $a['rev']);

        $bestDay = null;
        foreach ($byDay as $d) {
            if ($bestDay === null || $d['rev'] > $bestDay['rev']) {
                $bestDay = $d;
            }
        }
        $topMenuName = $byMenu ? (string) array_key_first($byMenu) : '-';
        $topMenuQty = $byMenu ? (int) $byMenu[$topMenuName]['qty'] : 0;

        $book = new XlsxWriter();

        // ------------------------------------------------------------------ 1. Ringkasan
        $book->addSheet('Ringkasan', $this->summarySheet(
            $subtitle,
            $meta,
            [
                'revenue' => $totalRevenue,
                'paid_count' => $paidCount,
                'portions' => $totalPortions,
                'avg' => $paidCount > 0 ? (int) round($totalRevenue / $paidCount) : 0,
                'biggest' => $biggest,
                'top_menu' => $byMenu ? $topMenuName . ' (' . $topMenuQty . ' porsi)' : '-',
                'best_day' => $bestDay ? $this->longDate($bestDay['date']) : '-',
                'best_day_rev' => $bestDay ? (int) $bestDay['rev'] : 0,
                'rows' => count($records),
            ]
        ), $this->summaryOpts());

        // ------------------------------------------------------------------ 2. Transaksi
        $cols = [
            ['h' => 'No', 'w' => 6, 't' => 'int'],
            ['h' => 'Kode Pesanan', 'w' => 22, 't' => 'text'],
            ['h' => 'Tanggal Pesan', 'w' => 14, 't' => 'date'],
            ['h' => 'Hari', 'w' => 11, 't' => 'center'],
            ['h' => 'Bulan', 'w' => 12, 't' => 'center'],
            ['h' => 'Tahun', 'w' => 8, 't' => 'center'],
            ['h' => 'Jam Pesan', 'w' => 11, 't' => 'time'],
            ['h' => 'Tanggal Bayar', 'w' => 14, 't' => 'date'],
            ['h' => 'Jam Bayar', 'w' => 11, 't' => 'time'],
            ['h' => 'Pelanggan', 'w' => 20, 't' => 'text'],
            ['h' => 'Kios / Mesin', 'w' => 24, 't' => 'text'],
            ['h' => 'Lokasi', 'w' => 20, 't' => 'text'],
            ['h' => 'Slot', 'w' => 9, 't' => 'center'],
            ['h' => 'Detail Menu', 'w' => 38, 't' => 'wrap'],
            ['h' => 'Jumlah Porsi', 'w' => 10, 't' => 'int'],
            ['h' => 'Metode Pembayaran', 'w' => 16, 't' => 'center'],
            ['h' => 'Referensi Gateway', 'w' => 24, 't' => 'text'],
            ['h' => 'Status Pesanan', 'w' => 16, 't' => 'status'],
            ['h' => 'Status Pembayaran', 'w' => 16, 't' => 'status'],
            ['h' => 'Total (Rp)', 'w' => 16, 't' => 'money'],
        ];
        $data = [];
        foreach ($records as $r) {
            $c = $r['created'];
            $p = $r['paid_at'];
            $data[] = [
                $r['no'],
                $r['code'],
                $this->serial($c),
                $c ? self::DAYS[(int) $c->format('w')] : null,
                $c ? self::MONTHS[(int) $c->format('n') - 1] : null,
                $c ? (int) $c->format('Y') : null,
                $this->timeFraction($c),
                $this->serial($p),
                $this->timeFraction($p),
                $this->cellText($r['customer']),
                $this->cellText($r['machine']),
                $this->cellText($r['location']),
                $this->cellText($r['slots']),
                $this->cellText($r['menu']),
                $r['qty'],
                $this->cellText($r['method']),
                $this->cellText($r['reference']),
                $this->orderStatusLabel($r['status']),
                $this->payStatusLabel($r['pay_status']),
                $r['amount'],
            ];
        }
        $t = $this->tableSheet(
            'DAFTAR TRANSAKSI',
            $subtitle . ($paidOnly ? '  •  hanya transaksi dibayar' : '  •  semua status'),
            $cols,
            $data,
            ['label' => $paidOnly ? 'TOTAL' : 'TOTAL (semua status)', 'labelCol' => 1, 'sum' => [14, 19], 'text' => [13 => count($records) . ' transaksi']]
        );
        $book->addSheet('Transaksi', $t['rows'], $t['opts'] + ['tabColor' => 'FFFF6A13', 'dataBars' => $t['dataBars'](19, 'FFFFB38A')]);

        // ------------------------------------------------------------------ 3. Rekap Harian / Bulanan
        $monthly = $this->useMonthly($meta, $byDay);
        if ($monthly) {
            $agg = [];
            foreach ($byDay as $d) {
                $k = $d['date']->format('Y-m');
                $agg[$k] ??= ['trx' => 0, 'qty' => 0, 'rev' => 0, 'date' => $d['date']];
                $agg[$k]['trx'] += $d['trx'];
                $agg[$k]['qty'] += $d['qty'];
                $agg[$k]['rev'] += $d['rev'];
            }
            ksort($agg);
            $rcols = [
                ['h' => 'Bulan', 'w' => 16, 't' => 'center'],
                ['h' => 'Tahun', 'w' => 10, 't' => 'center'],
                ['h' => 'Jumlah Transaksi', 'w' => 16, 't' => 'int'],
                ['h' => 'Porsi Terjual', 'w' => 14, 't' => 'int'],
                ['h' => 'Pendapatan', 'w' => 20, 't' => 'money'],
                ['h' => 'Rata-rata / Transaksi', 'w' => 20, 't' => 'money'],
                ['h' => 'Kontribusi', 'w' => 13, 't' => 'pct'],
            ];
            $rdata = [];
            foreach ($agg as $m) {
                $rdata[] = [
                    self::MONTHS[(int) $m['date']->format('n') - 1],
                    (int) $m['date']->format('Y'),
                    $m['trx'],
                    $m['qty'],
                    $m['rev'],
                    $m['trx'] > 0 ? (int) round($m['rev'] / $m['trx']) : 0,
                    $totalRevenue > 0 ? $m['rev'] / $totalRevenue : 0.0,
                ];
            }
            $rname = 'Rekap Bulanan';
            $rtitle = 'REKAP PENDAPATAN PER BULAN';
        } else {
            $rcols = [
                ['h' => 'Tanggal', 'w' => 14, 't' => 'date'],
                ['h' => 'Hari', 'w' => 13, 't' => 'center'],
                ['h' => 'Jumlah Transaksi', 'w' => 16, 't' => 'int'],
                ['h' => 'Porsi Terjual', 'w' => 14, 't' => 'int'],
                ['h' => 'Pendapatan', 'w' => 20, 't' => 'money'],
                ['h' => 'Rata-rata / Transaksi', 'w' => 20, 't' => 'money'],
                ['h' => 'Kontribusi', 'w' => 13, 't' => 'pct'],
            ];
            $rdata = [];
            foreach ($this->dayRange($meta, $byDay) as $key) {
                $d = $byDay[$key] ?? null;
                $date = $d['date'] ?? CarbonImmutable::parse($key);
                $trx = $d['trx'] ?? 0;
                $rev = $d['rev'] ?? 0;
                $rdata[] = [
                    $this->serial($date),
                    self::DAYS[(int) $date->format('w')],
                    $trx,
                    $d['qty'] ?? 0,
                    $rev,
                    $trx > 0 ? (int) round($rev / $trx) : 0,
                    $totalRevenue > 0 ? $rev / $totalRevenue : 0.0,
                ];
            }
            $rname = 'Rekap Harian';
            $rtitle = 'REKAP PENDAPATAN PER HARI';
        }
        $r = $this->tableSheet(
            $rtitle,
            $subtitle . '  •  dihitung dari transaksi dibayar',
            $rcols,
            $rdata,
            ['label' => 'TOTAL', 'labelCol' => 0, 'sum' => [2, 3, 4]]
        );
        $book->addSheet($rname, $r['rows'], $r['opts'] + ['tabColor' => 'FF1E293B', 'dataBars' => $r['dataBars'](4, 'FFFF6A13')]);

        // ------------------------------------------------------------------ 4. Rekap Menu
        $mcols = [
            ['h' => 'Peringkat', 'w' => 10, 't' => 'int'],
            ['h' => 'Nama Menu', 'w' => 34, 't' => 'text'],
            ['h' => 'Porsi Terjual', 'w' => 14, 't' => 'int'],
            ['h' => 'Jumlah Transaksi', 'w' => 16, 't' => 'int'],
            ['h' => 'Harga Rata-rata', 'w' => 18, 't' => 'money'],
            ['h' => 'Pendapatan', 'w' => 20, 't' => 'money'],
            ['h' => 'Kontribusi', 'w' => 13, 't' => 'pct'],
        ];
        $mdata = [];
        $rank = 0;
        foreach ($byMenu as $name => $m) {
            $rank++;
            $mdata[] = [
                $rank,
                $this->cellText((string) $name),
                $m['qty'],
                count($m['orders']),
                $m['qty'] > 0 ? (int) round($m['rev'] / $m['qty']) : 0,
                $m['rev'],
                $totalRevenue > 0 ? $m['rev'] / $totalRevenue : 0.0,
            ];
        }
        $mm = $this->tableSheet(
            'REKAP PENJUALAN PER MENU',
            $subtitle . '  •  diurutkan dari pendapatan tertinggi',
            $mcols,
            $mdata,
            ['label' => 'TOTAL', 'labelCol' => 1, 'sum' => [2, 5]]
        );
        $book->addSheet('Rekap Menu', $mm['rows'], $mm['opts'] + ['tabColor' => 'FF10B981', 'dataBars' => $mm['dataBars'](5, 'FF34D399')]);

        // ------------------------------------------------------------------ 5. Rincian Item
        $icols = [
            ['h' => 'No', 'w' => 6, 't' => 'int'],
            ['h' => 'Kode Pesanan', 'w' => 22, 't' => 'text'],
            ['h' => 'Tanggal', 'w' => 14, 't' => 'date'],
            ['h' => 'Hari', 'w' => 11, 't' => 'center'],
            ['h' => 'Jam', 'w' => 11, 't' => 'time'],
            ['h' => 'Nama Menu', 'w' => 32, 't' => 'text'],
            ['h' => 'Slot', 'w' => 9, 't' => 'center'],
            ['h' => 'Jumlah', 'w' => 10, 't' => 'int'],
            ['h' => 'Harga Satuan', 'w' => 16, 't' => 'money'],
            ['h' => 'Subtotal', 'w' => 18, 't' => 'money'],
            ['h' => 'Status Pesanan', 'w' => 16, 't' => 'status'],
        ];
        $idata = [];
        foreach ($lines as $n => $l) {
            $ref = $l['paid_at'] ?? $l['created'];
            $idata[] = [
                $n + 1,
                $l['code'],
                $this->serial($ref),
                $ref ? self::DAYS[(int) $ref->format('w')] : null,
                $this->timeFraction($ref),
                $this->cellText($l['menu']),
                $this->cellText($l['slot']),
                $l['qty'],
                $l['unit_price'],
                $l['subtotal'],
                $this->orderStatusLabel($l['status']),
            ];
        }
        $it = $this->tableSheet(
            'RINCIAN ITEM PER PESANAN',
            $subtitle . '  •  satu baris per menu yang dipesan',
            $icols,
            $idata,
            ['label' => 'TOTAL', 'labelCol' => 1, 'sum' => [7, 9]]
        );
        $book->addSheet('Rincian Item', $it['rows'], $it['opts'] + ['tabColor' => 'FF6366F1']);

        return $book->build();
    }

    // =========================================================================
    // Pembangun sheet
    // =========================================================================

    /**
     * Tabel standar: banner judul, subjudul, header berwarna, baris zebra, baris total berumus.
     *
     * @param array<int, array{h: string, w: int|float, t: string}> $cols
     * @param array<int, array<int, mixed>> $data
     * @param array{label: string, labelCol: int, sum: array<int, int>, text?: array<int, string>} $totals
     * @return array{rows: array<int, array<int, mixed>>, opts: array<string, mixed>, dataBars: \Closure}
     */
    private function tableSheet(string $title, string $subtitle, array $cols, array $data, array $totals): array
    {
        $n = count($cols);
        $last = XlsxWriter::colLetterStatic($n - 1);

        $rows = [];
        $rows[] = $this->bannerRow($title, 'title', $n);
        $rows[] = $this->bannerRow($subtitle, 'subtitle', $n);
        $rows[] = array_fill(0, $n, null);

        $head = [];
        foreach ($cols as $c) {
            $head[] = ['v' => $c['h'], 's' => 'th'];
        }
        $rows[] = $head;

        $firstData = 5;
        $lastData = $firstData + count($data) - 1;

        if (count($data) === 0) {
            $empty = [['v' => 'Tidak ada data pada periode ini.', 's' => 'note']];
            for ($i = 1; $i < $n; $i++) {
                $empty[] = ['v' => null, 's' => 'note'];
            }
            $rows[] = $empty;
        }

        foreach ($data as $i => $row) {
            $alt = $i % 2 === 1;
            $out = [];
            foreach ($cols as $j => $c) {
                $out[] = ['v' => $row[$j] ?? null, 's' => $this->cellStyle($c['t'], $row[$j] ?? null, $alt)];
            }
            $rows[] = $out;
        }

        // baris total (rumus SUM + nilai cache)
        if (count($data) > 0) {
            $tot = [];
            foreach ($cols as $j => $c) {
                if (in_array($j, $totals['sum'], true)) {
                    $sum = 0;
                    foreach ($data as $row) {
                        $sum += (float) ($row[$j] ?? 0);
                    }
                    $colL = XlsxWriter::colLetterStatic($j);
                    $isMoney = $c['t'] === 'money';
                    $tot[] = [
                        'f' => "SUM({$colL}{$firstData}:{$colL}{$lastData})",
                        'v' => (int) round($sum),
                        's' => $isMoney ? 'totalMoney' : 'totalInt',
                    ];
                } elseif ($j === $totals['labelCol']) {
                    $tot[] = ['v' => $totals['label'], 's' => 'totalLabel'];
                } elseif (isset($totals['text'][$j])) {
                    $tot[] = ['v' => $totals['text'][$j], 's' => 'totalLabel'];
                } else {
                    $tot[] = ['v' => null, 's' => 'totalBlank'];
                }
            }
            $rows[] = $tot;
        }

        $widths = array_map(fn ($c) => $c['w'], $cols);
        $heights = [1 => 34, 2 => 20, 3 => 6, 4 => 32];
        if (count($data) > 0) {
            $heights[$lastData + 1] = 26;
        }

        $opts = [
            'colWidths' => $widths,
            'rowHeights' => $heights,
            'merges' => array_merge(["A1:{$last}1", "A2:{$last}2"], count($data) === 0 ? ["A5:{$last}5"] : []),
            'freezeRows' => 4,
            'landscape' => true,
        ];
        if (count($data) > 0) {
            $opts['autoFilter'] = "A4:{$last}{$lastData}";
        }

        $dataBars = function (int $colIndex, string $argb) use ($firstData, $lastData, $data): array {
            if (count($data) === 0) {
                return [];
            }
            $l = XlsxWriter::colLetterStatic($colIndex);

            return ["{$l}{$firstData}:{$l}{$lastData}" => $argb];
        };

        return ['rows' => $rows, 'opts' => $opts, 'dataBars' => $dataBars];
    }

    /** @return array<int, mixed> */
    private function bannerRow(string $text, string $style, int $n): array
    {
        $row = [['v' => $text, 's' => $style]];
        for ($i = 1; $i < $n; $i++) {
            $row[] = ['v' => null, 's' => $style];
        }

        return $row;
    }

    /**
     * @param array<string, mixed> $meta
     * @param array<string, mixed> $k
     * @return array<int, array<int, mixed>>
     */
    private function summarySheet(string $subtitle, array $meta, array $k): array
    {
        $kpi = fn (string $label, $value, string $style) => [
            ['v' => $label, 's' => 'kpiLabel'],
            ['v' => $value, 's' => $style],
        ];
        $info = fn (string $label, $value) => [
            ['v' => $label, 's' => 'infoLabel'],
            ['v' => $value, 's' => 'infoValue'],
        ];
        $pair = fn (array $a, array $b) => array_merge($a, $b);

        /** @var \DateTimeInterface $gen */
        $gen = $meta['generated_at'];

        return [
            $this->bannerRow('LAPORAN KEUANGAN HOTPAY', 'title', 4),
            $this->bannerRow($subtitle, 'subtitle', 4),
            $this->bannerRow('Dicetak: ' . $this->longDate($gen) . ' pukul ' . $gen->format('H:i:s') . ' (' . $meta['timezone'] . ')', 'subtitle', 4),
            [null, null, null, null],
            $this->bannerRow('RINGKASAN PENDAPATAN', 'section', 4),
            $pair($kpi('Total Pendapatan', $k['revenue'], 'kpiMoney'), $kpi('Transaksi Dibayar', $k['paid_count'], 'kpiInt')),
            $pair($kpi('Total Porsi Terjual', $k['portions'], 'kpiInt'), $kpi('Rata-rata per Transaksi', $k['avg'], 'kpiMoney')),
            $pair($kpi('Transaksi Terbesar', $k['biggest'], 'kpiMoney'), $kpi('Menu Terlaris', $k['top_menu'], 'kpiText')),
            $pair($kpi('Hari Pendapatan Tertinggi', $k['best_day'], 'kpiText'), $kpi('Pendapatan Hari Tertinggi', $k['best_day_rev'], 'kpiMoney')),
            [null, null, null, null],
            $this->bannerRow('INFORMASI LAPORAN', 'section', 4),
            $pair($info('Kios / Mesin', $meta['machines']), $info('Lokasi', $meta['locations'])),
            $pair($info('Periode', $meta['period_name']), $info('Rentang Waktu', $this->periodText($meta))),
            $pair($info('Cakupan Data', $meta['paid_only'] ? 'Hanya transaksi dibayar' : 'Semua status transaksi'), $info('Zona Waktu', $meta['timezone'])),
            $pair($info('Baris Transaksi', $k['rows']), $info('Sheet Tersedia', 'Transaksi, Rekap, Menu, Rincian')),
            [null, null, null, null],
            [['v' => 'Catatan: pendapatan dihitung dari transaksi berstatus Dibayar, Diproses, atau Selesai berdasarkan waktu pembayaran.', 's' => 'note'], ['v' => null, 's' => 'note'], ['v' => null, 's' => 'note'], ['v' => null, 's' => 'note']],
        ];
    }

    /** @return array<string, mixed> */
    private function summaryOpts(): array
    {
        return [
            'colWidths' => [30, 36, 32, 44],
            'rowHeights' => [1 => 36, 2 => 20, 3 => 20, 4 => 8, 5 => 24, 6 => 28, 7 => 28, 8 => 28, 9 => 28, 10 => 8, 11 => 24, 12 => 24, 13 => 24, 14 => 24, 15 => 24, 16 => 8, 17 => 30],
            'merges' => ['A1:D1', 'A2:D2', 'A3:D3', 'A5:D5', 'A11:D11', 'A17:D17'],
            'tabColor' => 'FFEA580C',
            'landscape' => true,
        ];
    }

    // =========================================================================
    // Helper
    // =========================================================================

    private function cellStyle(string $type, $value, bool $alt): string
    {
        return match ($type) {
            'money' => $alt ? 'moneyAlt' : 'money',
            'int' => $alt ? 'intAlt' : 'int',
            'date' => $alt ? 'dateAlt' : 'date',
            'time' => $alt ? 'timeAlt' : 'time',
            'pct' => $alt ? 'pctAlt' : 'pct',
            'center' => $alt ? 'tdAltC' : 'tdC',
            'wrap' => $alt ? 'tdAltWrap' : 'tdWrap',
            'status' => $this->statusStyle((string) $value),
            default => $alt ? 'tdAlt' : 'td',
        };
    }

    private function statusStyle(string $label): string
    {
        return match ($label) {
            'Dibayar', 'Selesai', 'Lunas' => 'stOk',
            'Diproses', 'Menunggu Bayar', 'Menunggu' => 'stWarn',
            'Gagal', 'Dibatalkan', 'Kedaluwarsa' => 'stBad',
            default => 'stInfo',
        };
    }

    private function orderStatusLabel(string $status): string
    {
        return self::ORDER_STATUS[strtolower($status)] ?? ucfirst($status);
    }

    private function payStatusLabel(string $status): string
    {
        return match (strtolower($status)) {
            'paid', 'settlement', 'capture', 'success' => 'Lunas',
            'pending' => 'Menunggu',
            'failed', 'deny', 'cancel', 'cancelled', 'expire', 'expired' => 'Gagal',
            default => ucfirst($status),
        };
    }

    /** Teks apa adanya untuk XLSX (sel inlineStr tidak pernah dievaluasi sebagai rumus). */
    private function cellText(string $text): string
    {
        return $text;
    }

    /** CSV: cegah "formula injection" (=, +, -, @) saat nama/teks dibuka di Excel. */
    private function safeText(string $text): string
    {
        if ($text !== '' && $text !== '-' && str_contains("=+-@\t\r", $text[0])) {
            return "'" . $text;
        }

        return $text;
    }

    /** "Minggu, 06 Desember 2026" */
    private function longDate(\DateTimeInterface $d): string
    {
        return self::DAYS[(int) $d->format('w')] . ', ' . $d->format('d') . ' ' . self::MONTHS[(int) $d->format('n') - 1] . ' ' . $d->format('Y');
    }

    /** @param array<string, mixed> $meta */
    private function periodText(array $meta): string
    {
        $s = $meta['start'];
        $e = $meta['end'];
        if (!$s || !$e) {
            return 'Seluruh data';
        }
        $short = fn (\DateTimeInterface $d) => $d->format('d') . ' ' . self::MONTHS[(int) $d->format('n') - 1] . ' ' . $d->format('Y');

        return $s->format('Y-m-d') === $e->format('Y-m-d') ? $short($s) : $short($s) . ' – ' . $short($e);
    }

    /** Bulanan bila rentang > 62 hari (mis. Tahun Ini / Semua), selain itu harian. */
    private function useMonthly(array $meta, array $byDay): bool
    {
        $keys = array_keys($byDay);
        $from = $meta['start'] ?? ($keys ? CarbonImmutable::parse($keys[0]) : null);
        $to = $meta['end'] ?? ($keys ? CarbonImmutable::parse($keys[count($keys) - 1]) : null);
        if (!$from || !$to) {
            return false;
        }

        return $from->diffInDays($to) > 62;
    }

    /**
     * Daftar tanggal (Y-m-d) untuk rekap harian: seluruh hari dalam periode, termasuk hari tanpa penjualan.
     *
     * @param array<string, mixed> $meta
     * @return array<int, string>
     */
    private function dayRange(array $meta, array $byDay): array
    {
        $keys = array_keys($byDay);
        $from = $meta['start'] ?? ($keys ? CarbonImmutable::parse($keys[0]) : null);
        $to = $meta['end'] ?? ($keys ? CarbonImmutable::parse($keys[count($keys) - 1]) : null);
        if (!$from || !$to) {
            return [];
        }

        $out = [];
        $cur = CarbonImmutable::parse($from->format('Y-m-d'));
        $stop = CarbonImmutable::parse($to->format('Y-m-d'));
        $guard = 0;
        while ($cur->lessThanOrEqualTo($stop) && $guard++ < 400) {
            $out[] = $cur->format('Y-m-d');
            $cur = $cur->addDay();
        }

        return $out;
    }

    /** Nomor seri tanggal Excel (hari sejak 1899-12-30). */
    private function serial(?\DateTimeInterface $d): ?int
    {
        if (!$d) {
            return null;
        }

        return (int) (gmmktime(0, 0, 0, (int) $d->format('n'), (int) $d->format('j'), (int) $d->format('Y')) / 86400) + 25569;
    }

    /** Pecahan hari untuk format jam Excel (0.5 = 12:00:00). */
    private function timeFraction(?\DateTimeInterface $d): ?float
    {
        if (!$d) {
            return null;
        }
        $sec = ((int) $d->format('G')) * 3600 + ((int) $d->format('i')) * 60 + (int) $d->format('s');

        return $sec / 86400;
    }
}

<?php

namespace App\Services\Reports;

use App\Models\Transaction;
use Carbon\CarbonImmutable;
use Illuminate\Support\Collection;

/**
 * Ekspor laporan keuangan transaksi (KF06) dalam format Excel (.xlsx) atau CSV (.csv).
 * File .xlsx dibangun langsung dengan pure PHP (ZIP store + OpenXML) tanpa ekstensi tambahan.
 */
class FinancialExportService
{
    /** @return array{rows: array<int, array<int, string|int>>, summary: array<string, int|string>, filename_base: string} */
    public function buildDataset(string $period = 'today', ?string $from = null, ?string $to = null, bool $paidOnly = true): array
    {
        $now = CarbonImmutable::now();

        [$start, $end, $label] = match ($period) {
            'today', 'hari_ini' => [$now->startOfDay(), $now->endOfDay(), 'hari-ini'],
            'week', 'minggu_ini' => [$now->startOfWeek(), $now->endOfWeek(), 'minggu-ini'],
            'month', 'bulan_ini' => [$now->startOfMonth(), $now->endOfMonth(), 'bulan-ini'],
            'year', 'tahun_ini' => [$now->startOfYear(), $now->endOfYear(), 'tahun-ini'],
            'custom' => [
                $from ? CarbonImmutable::parse($from)->startOfDay() : $now->startOfMonth(),
                $to ? CarbonImmutable::parse($to)->endOfDay() : $now->endOfDay(),
                'kustom',
            ],
            default => [null, null, 'semua'],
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

        $headers = [
            'No',
            'Kode Pesanan',
            'Tanggal Pesanan',
            'Waktu Bayar',
            'Pelanggan',
            'Kios / Mesin',
            'Slot',
            'Detail Menu',
            'Jumlah Porsi',
            'Metode Pembayaran',
            'Referensi Gateway',
            'Status Pesanan',
            'Status Pembayaran',
            'Total (Rp)',
        ];

        $rows = [$headers];
        $totalRevenue = 0;
        $totalPortions = 0;

        foreach ($transactions as $idx => $trx) {
            $qty = (int) $trx->items->sum('quantity');
            $amount = (int) round((float) $trx->total_amount);
            $isPaid = in_array($trx->status, RevenueReport::PAID_STATUSES, true);
            if ($isPaid) {
                $totalRevenue += $amount;
            }
            $totalPortions += $qty;

            $itemsText = $trx->items
                ->map(fn ($i) => ($i->product?->product_name ?? 'Menu') . ' x' . $i->quantity)
                ->implode(', ');

            $slotsText = $trx->items
                ->map(fn ($i) => $i->slot?->slot_code)
                ->filter()
                ->unique()
                ->implode(', ');

            $rows[] = [
                $idx + 1,
                $trx->order_code,
                $trx->created_at?->format('Y-m-d H:i:s') ?? '-',
                $trx->paid_at?->format('Y-m-d H:i:s') ?? '-',
                $trx->user?->full_name ?? 'Tamu',
                $trx->machine ? "{$trx->machine->machine_code} - {$trx->machine->machine_name}" : '-',
                $slotsText !== '' ? $slotsText : '-',
                $itemsText !== '' ? $itemsText : '-',
                $qty,
                $trx->payment?->payment_method ?? 'QRIS',
                $trx->payment?->gateway_reference ?? '-',
                $trx->status,
                $trx->payment?->status ?? 'pending',
                $amount,
            ];
        }

        $rows[] = [
            '',
            'TOTAL',
            '',
            '',
            '',
            '',
            '',
            $transactions->count() . ' transaksi',
            $totalPortions,
            '',
            '',
            '',
            '',
            $totalRevenue,
        ];

        return [
            'rows' => $rows,
            'summary' => [
                'period' => $period,
                'transactions_count' => $transactions->count(),
                'total_portions' => $totalPortions,
                'total_revenue' => $totalRevenue,
            ],
            'filename_base' => 'laporan-keuangan-hotpay-' . $label . '-' . $now->format('Ymd-His'),
        ];
    }

    public function toCsv(array $rows): string
    {
        $fh = fopen('php://temp', 'r+');
        fwrite($fh, "\xEF\xBB\xBF"); // UTF-8 BOM agar Excel langsung membaca karakter & kolom dengan benar
        foreach ($rows as $row) {
            fputcsv($fh, $row);
        }
        rewind($fh);
        $csv = stream_get_contents($fh);
        fclose($fh);

        return $csv === false ? '' : $csv;
    }

    /** Menghasilkan file .xlsx standar OpenXML tanpa membutuhkan ekstensi ZipArchive. */
    public function toXlsx(array $rows): string
    {
        $sheetRows = [];
        foreach ($rows as $rIdx => $row) {
            $rowNum = $rIdx + 1;
            $cells = [];
            foreach ($row as $cIdx => $val) {
                $col = $this->colLetter($cIdx);
                $ref = $col . $rowNum;
                if (is_int($val) || is_float($val)) {
                    $cells[] = "<c r=\"{$ref}\"><v>{$val}</v></c>";
                } else {
                    $escaped = htmlspecialchars((string) $val, ENT_XML1 | ENT_QUOTES, 'UTF-8');
                    $cells[] = "<c r=\"{$ref}\" t=\"inlineStr\"><is><t>{$escaped}</t></is></c>";
                }
            }
            $sheetRows[] = "<row r=\"{$rowNum}\">" . implode('', $cells) . '</row>';
        }

        $sheetXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            . '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            . '<sheetData>' . implode('', $sheetRows) . '</sheetData>'
            . '</worksheet>';

        $contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            . '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            . '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            . '<Default Extension="xml" ContentType="application/xml"/>'
            . '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            . '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
            . '</Types>';

        $rels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            . '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            . '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
            . '</Relationships>';

        $workbook = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            . '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
            . 'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            . '<sheets><sheet name="Laporan Keuangan" sheetId="1" r:id="rId1"/></sheets>'
            . '</workbook>';

        $workbookRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            . '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            . '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
            . '</Relationships>';

        return $this->buildZip([
            '[Content_Types].xml' => $contentTypes,
            '_rels/.rels' => $rels,
            'xl/workbook.xml' => $workbook,
            'xl/_rels/workbook.xml.rels' => $workbookRels,
            'xl/worksheets/sheet1.xml' => $sheetXml,
        ]);
    }

    private function colLetter(int $index): string
    {
        $letter = '';
        $n = $index;
        while ($n >= 0) {
            $letter = chr(65 + ($n % 26)) . $letter;
            $n = intdiv($n, 26) - 1;
        }

        return $letter;
    }

    /** @param array<string, string> $entries */
    private function buildZip(array $entries): string
    {
        $data = '';
        $centralDir = '';
        $offset = 0;

        foreach ($entries as $name => $content) {
            $crc = crc32($content);
            $len = strlen($content);
            $nameLen = strlen($name);

            $localHeader = pack(
                'VvvvvvVVVvv',
                0x04034B50, // local file header signature
                20,         // version needed
                0,          // general purpose bit flag
                0,          // compression method (0 = store)
                0,          // mod time
                0,          // mod date
                $crc,       // crc-32
                $len,       // compressed size
                $len,       // uncompressed size
                $nameLen,   // file name length
                0           // extra field length
            ) . $name;

            $data .= $localHeader . $content;

            $centralDir .= pack(
                'VvvvvvvVVVvvvvvVV',
                0x02014B50, // central file header signature
                20,         // version made by
                20,         // version needed
                0,          // flag
                0,          // method (store)
                0,          // mod time
                0,          // mod date
                $crc,       // crc-32
                $len,       // compressed size
                $len,       // uncompressed size
                $nameLen,   // file name length
                0,          // extra length
                0,          // comment length
                0,          // disk number start
                0,          // internal file attrs
                0,          // external file attrs
                $offset     // relative offset of local header
            ) . $name;

            $offset += strlen($localHeader) + $len;
        }

        $count = count($entries);
        $endRecord = pack(
            'VvvvvVVv',
            0x06054B50,         // end of central dir signature
            0,                  // disk number
            0,                  // central dir start disk
            $count,             // entries on this disk
            $count,             // total entries
            strlen($centralDir),
            $offset,            // offset of central dir
            0                   // comment length
        );

        return $data . $centralDir . $endRecord;
    }
}

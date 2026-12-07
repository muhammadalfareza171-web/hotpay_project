<?php

namespace App\Services\Reports;

/**
 * Penulis berkas .xlsx (OpenXML) murni PHP — tanpa ekstensi/paket tambahan.
 *
 * Mendukung: banyak sheet, warna & font, border, format angka (Rp, tanggal, jam, persen),
 * lebar kolom, tinggi baris, merge sel, freeze pane, filter, rumus SUM, dan data bar.
 *
 * Sel dapat berupa:
 *   - skalar (string|int|float|null)                  -> gaya bawaan
 *   - ['v' => nilai, 's' => 'namaGaya']                -> dengan gaya
 *   - ['f' => 'SUM(A1:A9)', 'v' => nilaiCache, 's' => 'namaGaya']  -> rumus
 */
class XlsxWriter
{
    /** @var array<int, array{name: string, rows: array<int, array<int, mixed>>, opts: array<string, mixed>}> */
    private array $sheets = [];

    // ------------------------------------------------------------------ gaya
    private const FONTS = [
        0 => '<font><sz val="10"/><color rgb="FF1E293B"/><name val="Calibri"/></font>',                 // normal
        1 => '<font><b/><sz val="10"/><color rgb="FF1E293B"/><name val="Calibri"/></font>',             // tebal
        2 => '<font><b/><sz val="10"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>',             // header tabel
        3 => '<font><b/><sz val="18"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>',             // judul
        4 => '<font><sz val="10"/><color rgb="FFFFE9DC"/><name val="Calibri"/></font>',                 // subjudul
        5 => '<font><b/><sz val="12"/><color rgb="FFC2410C"/><name val="Calibri"/></font>',             // judul seksi
        6 => '<font><i/><sz val="9"/><color rgb="FF64748B"/><name val="Calibri"/></font>',              // catatan
        7 => '<font><b/><sz val="10"/><color rgb="FF047857"/><name val="Calibri"/></font>',             // hijau
        8 => '<font><b/><sz val="10"/><color rgb="FFB45309"/><name val="Calibri"/></font>',             // amber
        9 => '<font><b/><sz val="10"/><color rgb="FFB91C1C"/><name val="Calibri"/></font>',             // merah
        10 => '<font><b/><sz val="13"/><color rgb="FFC2410C"/><name val="Calibri"/></font>',            // nilai KPI
        11 => '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>',            // baris total
        12 => '<font><b/><sz val="10"/><color rgb="FF3730A3"/><name val="Calibri"/></font>',            // info (indigo)
    ];

    private const FILLS = [
        0 => '<fill><patternFill patternType="none"/></fill>',
        1 => '<fill><patternFill patternType="gray125"/></fill>',
        2 => '<fill><patternFill patternType="solid"><fgColor rgb="FFFF6A13"/><bgColor indexed="64"/></patternFill></fill>', // oranye
        3 => '<fill><patternFill patternType="solid"><fgColor rgb="FF1E293B"/><bgColor indexed="64"/></patternFill></fill>', // navy
        4 => '<fill><patternFill patternType="solid"><fgColor rgb="FFF8FAFC"/><bgColor indexed="64"/></patternFill></fill>', // zebra
        5 => '<fill><patternFill patternType="solid"><fgColor rgb="FFFFF1E8"/><bgColor indexed="64"/></patternFill></fill>', // peach
        6 => '<fill><patternFill patternType="solid"><fgColor rgb="FFD1FAE5"/><bgColor indexed="64"/></patternFill></fill>', // mint
        7 => '<fill><patternFill patternType="solid"><fgColor rgb="FFFEF3C7"/><bgColor indexed="64"/></patternFill></fill>', // amber muda
        8 => '<fill><patternFill patternType="solid"><fgColor rgb="FFFEE2E2"/><bgColor indexed="64"/></patternFill></fill>', // merah muda
        9 => '<fill><patternFill patternType="solid"><fgColor rgb="FFE0E7FF"/><bgColor indexed="64"/></patternFill></fill>', // lavender
        10 => '<fill><patternFill patternType="solid"><fgColor rgb="FFFFFFFF"/><bgColor indexed="64"/></patternFill></fill>', // putih
        11 => '<fill><patternFill patternType="solid"><fgColor rgb="FFEA580C"/><bgColor indexed="64"/></patternFill></fill>', // banner
    ];

    private const BORDERS = [
        0 => '<border><left/><right/><top/><bottom/><diagonal/></border>',
        1 => '<border><left style="thin"><color rgb="FFE2E8F0"/></left><right style="thin"><color rgb="FFE2E8F0"/></right><top style="thin"><color rgb="FFE2E8F0"/></top><bottom style="thin"><color rgb="FFE2E8F0"/></bottom><diagonal/></border>',
        2 => '<border><left/><right/><top/><bottom style="medium"><color rgb="FFFF6A13"/></bottom><diagonal/></border>',
        3 => '<border><left style="thin"><color rgb="FF1E293B"/></left><right style="thin"><color rgb="FF1E293B"/></right><top style="medium"><color rgb="FFFF6A13"/></top><bottom style="thin"><color rgb="FF1E293B"/></bottom><diagonal/></border>',
        4 => '<border><left style="thin"><color rgb="FFFFB38A"/></left><right style="thin"><color rgb="FFFFB38A"/></right><top style="thin"><color rgb="FFFFB38A"/></top><bottom style="thin"><color rgb="FFFFB38A"/></bottom><diagonal/></border>',
    ];

    /** Format angka khusus (id mulai 164). */
    private const NUM_FMTS = [
        164 => '"Rp" #,##0',
        165 => '#,##0',
        166 => 'dd/mm/yyyy',
        167 => 'hh:mm:ss',
        168 => '0.0%',
    ];

    /**
     * nama => [fontId, fillId, borderId, numFmtId, horizontal, vertical, wrap]
     * Urutan = indeks xf (index 0 harus 'default').
     *
     * @var array<string, array{0:int,1:int,2:int,3:int,4:string,5:string,6:bool}>
     */
    private const STYLES = [
        'default'    => [0, 0, 0, 0, 'general', 'center', false],
        'title'      => [3, 11, 0, 0, 'left', 'center', false],
        'subtitle'   => [4, 11, 0, 0, 'left', 'center', false],
        'section'    => [5, 0, 2, 0, 'left', 'center', false],
        'note'       => [6, 0, 0, 0, 'left', 'center', true],
        'th'         => [2, 2, 1, 0, 'center', 'center', true],
        'td'         => [0, 10, 1, 0, 'left', 'center', false],
        'tdAlt'      => [0, 4, 1, 0, 'left', 'center', false],
        'tdC'        => [0, 10, 1, 0, 'center', 'center', false],
        'tdAltC'     => [0, 4, 1, 0, 'center', 'center', false],
        'tdWrap'     => [0, 10, 1, 0, 'left', 'center', true],
        'tdAltWrap'  => [0, 4, 1, 0, 'left', 'center', true],
        'money'      => [0, 10, 1, 164, 'right', 'center', false],
        'moneyAlt'   => [0, 4, 1, 164, 'right', 'center', false],
        'int'        => [0, 10, 1, 165, 'center', 'center', false],
        'intAlt'     => [0, 4, 1, 165, 'center', 'center', false],
        'date'       => [0, 10, 1, 166, 'center', 'center', false],
        'dateAlt'    => [0, 4, 1, 166, 'center', 'center', false],
        'time'       => [0, 10, 1, 167, 'center', 'center', false],
        'timeAlt'    => [0, 4, 1, 167, 'center', 'center', false],
        'pct'        => [0, 10, 1, 168, 'center', 'center', false],
        'pctAlt'     => [0, 4, 1, 168, 'center', 'center', false],
        'stOk'       => [7, 6, 1, 0, 'center', 'center', false],
        'stWarn'     => [8, 7, 1, 0, 'center', 'center', false],
        'stBad'      => [9, 8, 1, 0, 'center', 'center', false],
        'stInfo'     => [12, 9, 1, 0, 'center', 'center', false],
        'totalLabel' => [11, 3, 3, 0, 'left', 'center', false],
        'totalMoney' => [11, 3, 3, 164, 'right', 'center', false],
        'totalInt'   => [11, 3, 3, 165, 'center', 'center', false],
        'totalBlank' => [11, 3, 3, 0, 'center', 'center', false],
        'kpiLabel'   => [1, 5, 4, 0, 'left', 'center', false],
        'kpiMoney'   => [10, 5, 4, 164, 'right', 'center', false],
        'kpiInt'     => [10, 5, 4, 165, 'right', 'center', false],
        'kpiText'    => [10, 5, 4, 0, 'right', 'center', true],
        'infoLabel'  => [1, 4, 1, 0, 'left', 'center', false],
        'infoValue'  => [0, 10, 1, 0, 'left', 'center', true],
    ];

    /**
     * @param array<int, array<int, mixed>> $rows baris-baris sel (indeks 0 = baris 1)
     * @param array<string, mixed> $opts colWidths:int[]  rowHeights:array<int,float>(baris 1-based)
     *        merges:string[]  freezeRows:int  freezeCols:int  autoFilter:string  tabColor:string(ARGB)
     *        dataBars:array<string,string>(range=>ARGB)  landscape:bool
     */
    public function addSheet(string $name, array $rows, array $opts = []): void
    {
        $this->sheets[] = ['name' => $this->cleanSheetName($name), 'rows' => $rows, 'opts' => $opts];
    }

    public function build(): string
    {
        $files = [];

        $overrides = '';
        $sheetEntries = '';
        $wbRels = '';
        foreach ($this->sheets as $i => $sheet) {
            $n = $i + 1;
            $files["xl/worksheets/sheet{$n}.xml"] = $this->sheetXml($sheet['rows'], $sheet['opts'], $i === 0);
            $overrides .= '<Override PartName="/xl/worksheets/sheet' . $n . '.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>';
            $sheetEntries .= '<sheet name="' . $this->esc($sheet['name']) . '" sheetId="' . $n . '" r:id="rId' . $n . '"/>';
            $wbRels .= '<Relationship Id="rId' . $n . '" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet' . $n . '.xml"/>';
        }
        $stylesRid = count($this->sheets) + 1;
        $wbRels .= '<Relationship Id="rId' . $stylesRid . '" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>';

        $head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';

        $files['[Content_Types].xml'] = $head
            . '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            . '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            . '<Default Extension="xml" ContentType="application/xml"/>'
            . '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            . '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
            . $overrides
            . '</Types>';

        $files['_rels/.rels'] = $head
            . '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            . '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
            . '</Relationships>';

        $files['xl/workbook.xml'] = $head
            . '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
            . 'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            . '<bookViews><workbookView xWindow="0" yWindow="0" windowWidth="28800" windowHeight="15000"/></bookViews>'
            . '<sheets>' . $sheetEntries . '</sheets>'
            . '</workbook>';

        $files['xl/_rels/workbook.xml.rels'] = $head
            . '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            . $wbRels
            . '</Relationships>';

        $files['xl/styles.xml'] = $this->stylesXml($head);

        return $this->buildZip($files);
    }

    // --------------------------------------------------------------- styles.xml
    private function stylesXml(string $head): string
    {
        $numFmts = '';
        foreach (self::NUM_FMTS as $id => $code) {
            $numFmts .= '<numFmt numFmtId="' . $id . '" formatCode="' . $this->esc($code) . '"/>';
        }

        $xfs = '';
        foreach (self::STYLES as $spec) {
            [$font, $fill, $border, $fmt, $h, $v, $wrap] = $spec;
            $xfs .= '<xf numFmtId="' . $fmt . '" fontId="' . $font . '" fillId="' . $fill . '" borderId="' . $border . '" xfId="0"'
                . ' applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">'
                . '<alignment horizontal="' . $h . '" vertical="' . $v . '"' . ($wrap ? ' wrapText="1"' : '') . '/>'
                . '</xf>';
        }

        return $head
            . '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            . '<numFmts count="' . count(self::NUM_FMTS) . '">' . $numFmts . '</numFmts>'
            . '<fonts count="' . count(self::FONTS) . '">' . implode('', self::FONTS) . '</fonts>'
            . '<fills count="' . count(self::FILLS) . '">' . implode('', self::FILLS) . '</fills>'
            . '<borders count="' . count(self::BORDERS) . '">' . implode('', self::BORDERS) . '</borders>'
            . '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
            . '<cellXfs count="' . count(self::STYLES) . '">' . $xfs . '</cellXfs>'
            . '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
            . '</styleSheet>';
    }

    private function styleIndex(?string $name): int
    {
        if ($name === null) {
            return 0;
        }
        $idx = array_search($name, array_keys(self::STYLES), true);

        return $idx === false ? 0 : (int) $idx;
    }

    // ------------------------------------------------------------------- sheet
    /**
     * @param array<int, array<int, mixed>> $rows
     * @param array<string, mixed> $opts
     */
    private function sheetXml(array $rows, array $opts, bool $selected): string
    {
        $maxCols = 1;
        foreach ($rows as $row) {
            $maxCols = max($maxCols, count($row));
        }
        $maxRows = max(1, count($rows));
        $heights = $opts['rowHeights'] ?? [];

        $sheetData = '';
        foreach (array_values($rows) as $rIdx => $row) {
            $rowNum = $rIdx + 1;
            $cells = '';
            foreach (array_values($row) as $cIdx => $cell) {
                $cells .= $this->cellXml($this->colLetter($cIdx) . $rowNum, $cell);
            }
            $ht = isset($heights[$rowNum]) ? ' ht="' . $this->num((float) $heights[$rowNum]) . '" customHeight="1"' : '';
            $sheetData .= '<row r="' . $rowNum . '"' . $ht . '>' . $cells . '</row>';
        }

        $freezeRows = (int) ($opts['freezeRows'] ?? 0);
        $freezeCols = (int) ($opts['freezeCols'] ?? 0);
        $pane = '';
        if ($freezeRows > 0 || $freezeCols > 0) {
            $topLeft = $this->colLetter($freezeCols) . ($freezeRows + 1);
            $active = $freezeRows > 0 && $freezeCols > 0 ? 'bottomRight' : ($freezeRows > 0 ? 'bottomLeft' : 'topRight');
            $pane = '<pane'
                . ($freezeCols > 0 ? ' xSplit="' . $freezeCols . '"' : '')
                . ($freezeRows > 0 ? ' ySplit="' . $freezeRows . '"' : '')
                . ' topLeftCell="' . $topLeft . '" activePane="' . $active . '" state="frozen"/>'
                . '<selection pane="' . $active . '" activeCell="' . $topLeft . '" sqref="' . $topLeft . '"/>';
        }

        $cols = '';
        foreach (($opts['colWidths'] ?? []) as $i => $w) {
            $n = $i + 1;
            $cols .= '<col min="' . $n . '" max="' . $n . '" width="' . $this->num((float) $w) . '" customWidth="1"/>';
        }

        $merges = '';
        $mergeList = $opts['merges'] ?? [];
        if ($mergeList) {
            $merges = '<mergeCells count="' . count($mergeList) . '">';
            foreach ($mergeList as $m) {
                $merges .= '<mergeCell ref="' . $this->esc($m) . '"/>';
            }
            $merges .= '</mergeCells>';
        }

        $cond = '';
        $prio = 1;
        foreach (($opts['dataBars'] ?? []) as $range => $argb) {
            $cond .= '<conditionalFormatting sqref="' . $this->esc($range) . '">'
                . '<cfRule type="dataBar" priority="' . $prio++ . '"><dataBar>'
                . '<cfvo type="num" val="0"/><cfvo type="max"/><color rgb="' . $this->esc($argb) . '"/>'
                . '</dataBar></cfRule></conditionalFormatting>';
        }

        $landscape = ($opts['landscape'] ?? false) === true;

        return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            . '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
            . 'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            . '<sheetPr>'
            . (isset($opts['tabColor']) ? '<tabColor rgb="' . $this->esc((string) $opts['tabColor']) . '"/>' : '')
            . '<pageSetUpPr fitToPage="1"/></sheetPr>'
            . '<dimension ref="A1:' . $this->colLetter($maxCols - 1) . $maxRows . '"/>'
            . '<sheetViews><sheetView workbookViewId="0" showGridLines="0" zoomScale="100"' . ($selected ? ' tabSelected="1"' : '') . '>'
            . $pane
            . '</sheetView></sheetViews>'
            . '<sheetFormatPr defaultRowHeight="18"/>'
            . ($cols !== '' ? '<cols>' . $cols . '</cols>' : '')
            . '<sheetData>' . $sheetData . '</sheetData>'
            . (isset($opts['autoFilter']) ? '<autoFilter ref="' . $this->esc((string) $opts['autoFilter']) . '"/>' : '')
            . $merges
            . $cond
            . '<pageMargins left="0.4" right="0.4" top="0.6" bottom="0.6" header="0.3" footer="0.3"/>'
            . '<pageSetup paperSize="9" orientation="' . ($landscape ? 'landscape' : 'portrait') . '" fitToWidth="1" fitToHeight="0"/>'
            . '</worksheet>';
    }

    /** @param mixed $cell */
    private function cellXml(string $ref, $cell): string
    {
        $style = null;
        $formula = null;
        $value = $cell;

        if (is_array($cell)) {
            $style = $cell['s'] ?? null;
            $formula = $cell['f'] ?? null;
            $value = $cell['v'] ?? null;
        }

        $s = $this->styleIndex($style);
        $sAttr = $s > 0 ? ' s="' . $s . '"' : '';

        if ($formula !== null) {
            $cached = is_int($value) || is_float($value) ? '<v>' . $this->num($value) . '</v>' : '';

            return '<c r="' . $ref . '"' . $sAttr . '><f>' . $this->esc((string) $formula) . '</f>' . $cached . '</c>';
        }

        if ($value === null || $value === '') {
            return $s > 0 ? '<c r="' . $ref . '"' . $sAttr . '/>' : '';
        }

        if (is_int($value) || is_float($value)) {
            return '<c r="' . $ref . '"' . $sAttr . '><v>' . $this->num($value) . '</v></c>';
        }

        return '<c r="' . $ref . '"' . $sAttr . ' t="inlineStr"><is><t xml:space="preserve">' . $this->esc((string) $value) . '</t></is></c>';
    }

    // ----------------------------------------------------------------- helper
    /** @param int|float $v */
    private function num($v): string
    {
        if (is_int($v)) {
            return (string) $v;
        }
        $s = rtrim(rtrim(sprintf('%.10F', $v), '0'), '.');

        return ($s === '' || $s === '-0') ? '0' : $s;
    }

    private function esc(string $s): string
    {
        // buang karakter kontrol yang tidak valid di XML 1.0
        $s = preg_replace('/[\x00-\x08\x0B\x0C\x0E-\x1F]/', '', $s) ?? '';

        return htmlspecialchars($s, ENT_XML1 | ENT_QUOTES, 'UTF-8');
    }

    private function cleanSheetName(string $name): string
    {
        $name = preg_replace('/[\[\]\:\*\?\/\\\\]/', ' ', $name) ?? 'Sheet';
        $name = trim($name);

        return mb_substr($name === '' ? 'Sheet' : $name, 0, 31);
    }

    public static function colLetterStatic(int $index): string
    {
        $letter = '';
        $n = $index;
        while ($n >= 0) {
            $letter = chr(65 + ($n % 26)) . $letter;
            $n = intdiv($n, 26) - 1;
        }

        return $letter;
    }

    private function colLetter(int $index): string
    {
        return self::colLetterStatic($index);
    }

    // -------------------------------------------------------------------- zip
    /** @param array<string, string> $entries */
    private function buildZip(array $entries): string
    {
        $now = getdate();
        $dosTime = (($now['hours'] & 0x1F) << 11) | (($now['minutes'] & 0x3F) << 5) | (int) floor(($now['seconds'] & 0x3F) / 2);
        $dosDate = ((max(1980, $now['year']) - 1980) << 9) | (($now['mon'] & 0x0F) << 5) | ($now['mday'] & 0x1F);

        $data = '';
        $centralDir = '';
        $offset = 0;
        $canDeflate = function_exists('gzdeflate');

        foreach ($entries as $name => $content) {
            $crc = crc32($content);
            $usize = strlen($content);
            $method = 0;
            $payload = $content;
            if ($canDeflate && $usize > 0) {
                $packed = gzdeflate($content, 6);
                if ($packed !== false && strlen($packed) < $usize) {
                    $method = 8;
                    $payload = $packed;
                }
            }
            $csize = strlen($payload);
            $nameLen = strlen($name);

            $localHeader = pack(
                'VvvvvvVVVvv',
                0x04034B50,
                20,
                0,
                $method,
                $dosTime,
                $dosDate,
                $crc,
                $csize,
                $usize,
                $nameLen,
                0
            ) . $name;

            $data .= $localHeader . $payload;

            $centralDir .= pack(
                'VvvvvvvVVVvvvvvVV',
                0x02014B50,
                20,
                20,
                0,
                $method,
                $dosTime,
                $dosDate,
                $crc,
                $csize,
                $usize,
                $nameLen,
                0,
                0,
                0,
                0,
                0,
                $offset
            ) . $name;

            $offset += strlen($localHeader) + $csize;
        }

        $count = count($entries);
        $endRecord = pack(
            'VvvvvVVv',
            0x06054B50,
            0,
            0,
            $count,
            $count,
            strlen($centralDir),
            $offset,
            0
        );

        return $data . $centralDir . $endRecord;
    }
}

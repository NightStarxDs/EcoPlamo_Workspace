<?php

namespace App\Services;

use RuntimeException;
use ZipArchive;

/**
 * Generator file Excel (.xlsx) OpenXML murni tanpa dependensi eksternal.
 * Menghasilkan file .xlsx valid dengan styling tabel, lebar kolom, dan format angka.
 */
class SimpleXlsxExport
{
    /**
     * Membuat file .xlsx sementara dan mengembalikan path-nya.
     *
     * @param  array<string, mixed>  $data  Hasil buildAgregatData()
     * @param  string  $petugasNama
     * @param  string  $nipVer
     */
    public static function generateDlhReport(array $data, string $petugasNama, string $nipVer): string
    {
        $ov = $data['overview'];
        $ver = $data['verifikasi_periode'];
        $periodeLabel = (string) ($data['periode']['label'] ?? '-');
        $statusLabel = ($ver && ($ver['status'] ?? '') === 'diverifikasi')
            ? 'Terverifikasi'
            : ucfirst((string) ($ver['status'] ?? 'Menunggu Verifikasi'));
        $waktuVer = (string) ($ver['tanggal_verifikasi'] ?? '-');

        return self::buildWorkbookFromPayload(
            title: 'REKAPITULASI AUDIT BANK SAMPAH UNIT (BSU) - ECO PLAMO',
            subtitle: "Dinas Lingkungan Hidup (DLH) | Periode: {$periodeLabel}",
            sheetName: 'Rekapitulasi DLH',
            metaRows: [
                ['Total Sampah Terkumpul', (float) $ov['total_sampah_kg'], 'n7', 'Kg'],
                ['Total Nilai Konversi', (float) $ov['total_nilai_rp'], 'n8', 'Rp'],
                ['Dana Tunai Dicairkan Warga', (float) $ov['total_dicairkan_rp'], 'n8', 'Rp'],
                ['Nasabah Aktif & Posko', "{$ov['total_warga']} Warga ({$ov['total_rt_rw']} Posko RT/RW)", 's', ''],
                ['Status Verifikasi DLH', "{$statusLabel} ({$waktuVer})", 's', ''],
                ['Petugas Verifikator', "{$petugasNama} (NIP: {$nipVer})", 's', ''],
            ],
            categories: $data['rincian_kategori'] ?? [],
            totalKg: (float) $ov['total_sampah_kg'],
            totalNilaiRp: (float) $ov['total_nilai_rp'],
        );
    }

    /**
     * Membuat file .xlsx laporan bulanan Pengurus BSU (US-09).
     */
    public static function generatePengurusReport(array $data, string $pengurusNama, string $jabatan): string
    {
        $ringkasan = $data['ringkasan'];
        $periodeLabel = (string) ($data['periode']['nama_bulan'] ?? '-');
        $statusVer = (string) ($data['status_verifikasi_dlh']['label'] ?? 'Menunggu Verifikasi DLH');

        return self::buildWorkbookFromPayload(
            title: 'LAPORAN REKAPITULASI BULANAN POSKO - ECO PLAMO',
            subtitle: "Bank Sampah Unit (BSU) | Periode: {$periodeLabel}",
            sheetName: 'Laporan Bulanan BSU',
            metaRows: [
                ['Total Berat Sampah', (float) $ringkasan['total_berat_kg'], 'n7', 'Kg'],
                ['Total Nilai Konversi', (float) $ringkasan['total_nilai_rp'], 'n8', 'Rp'],
                ['Total Klaim Cair Disetujui', (float) $ringkasan['total_pencairan_rp'], 'n8', 'Rp'],
                ['Jumlah Transaksi Setoran', (int) $ringkasan['total_transaksi'], 'n6', 'Transaksi'],
                ['Status Verifikasi DLH', $statusVer, 's', ''],
                ['Pengurus Posko', "{$pengurusNama} ({$jabatan})", 's', ''],
            ],
            categories: $data['rincian_kategori'] ?? [],
            totalKg: (float) $ringkasan['total_berat_kg'],
            totalNilaiRp: (float) $ringkasan['total_nilai_rp'],
        );
    }

    /**
     * Shared OpenXML XLSX builder untuk DLH (US-10) dan Pengurus (US-09).
     */
    private static function buildWorkbookFromPayload(
        string $title,
        string $subtitle,
        string $sheetName,
        array $metaRows,
        array $categories,
        float $totalKg,
        float $totalNilaiRp,
    ): string {
        $tmpPath = tempnam(sys_get_temp_dir(), 'ecoplamo_xlsx_');
        if ($tmpPath === false) {
            throw new RuntimeException('Gagal membuat file sementara XLSX.');
        }

        $zip = new ZipArchive();
        if ($zip->open($tmpPath, ZipArchive::OVERWRITE | ZipArchive::CREATE) !== true) {
            throw new RuntimeException('Gagal membuka arsip XLSX.');
        }

        $rows = [];
        $rows[] = [['v' => $title, 't' => 's', 's' => 1]];
        $rows[] = [['v' => $subtitle, 't' => 's', 's' => 2]];
        $rows[] = [];

        foreach ($metaRows as [$label, $val, $typeKey, $unit]) {
            $cellVal = match ($typeKey) {
                'n6' => ['v' => (int) $val, 't' => 'n', 's' => 6],
                'n7' => ['v' => (float) $val, 't' => 'n', 's' => 7],
                'n8' => ['v' => (float) $val, 't' => 'n', 's' => 8],
                default => ['v' => (string) $val, 't' => 's', 's' => 0],
            };
            $row = [
                ['v' => $label, 't' => 's', 's' => 3],
                ['v' => '', 't' => 's', 's' => 0],
                $cellVal,
            ];
            if ($unit !== '') {
                $row[] = ['v' => $unit, 't' => 's', 's' => 0];
            }
            $rows[] = $row;
        }

        $rows[] = [];
        $headerRowIdx = count($rows) + 1;
        $rows[] = [
            ['v' => 'No', 't' => 's', 's' => 4],
            ['v' => 'Kode', 't' => 's', 's' => 4],
            ['v' => 'Kategori Sampah', 't' => 's', 's' => 4],
            ['v' => 'Jenis Item', 't' => 's', 's' => 4],
            ['v' => 'Jml Setoran', 't' => 's', 's' => 4],
            ['v' => 'Total Berat (Kg)', 't' => 's', 's' => 4],
            ['v' => 'Total Nilai Konversi (Rp)', 't' => 's', 's' => 4],
        ];

        if (empty($categories)) {
            $rows[] = [
                ['v' => '-', 't' => 's', 's' => 5],
                ['v' => '-', 't' => 's', 's' => 5],
                ['v' => 'Belum ada transaksi setoran pada periode ini.', 't' => 's', 's' => 5],
                ['v' => '-', 't' => 's', 's' => 5],
                ['v' => 0, 't' => 'n', 's' => 6],
                ['v' => 0, 't' => 'n', 's' => 7],
                ['v' => 0, 't' => 'n', 's' => 8],
            ];
        } else {
            foreach ($categories as $idx => $kat) {
                $rows[] = [
                    ['v' => $idx + 1, 't' => 'n', 's' => 9],
                    ['v' => (string) ($kat['kode'] ?? '-'), 't' => 's', 's' => 9],
                    ['v' => (string) $kat['nama_kategori'], 't' => 's', 's' => 5],
                    ['v' => (string) (($kat['jumlah_item'] ?? 1) . ' item'), 't' => 's', 's' => 9],
                    ['v' => (int) ($kat['jumlah_transaksi'] ?? 0), 't' => 'n', 's' => 6],
                    ['v' => (float) ($kat['total_berat_kg'] ?? $kat['total_berat'] ?? 0), 't' => 'n', 's' => 7],
                    ['v' => (float) ($kat['total_nilai_rp'] ?? $kat['total_subtotal'] ?? 0), 't' => 'n', 's' => 8],
                ];
            }
        }

        $rows[] = [
            ['v' => '', 't' => 's', 's' => 10],
            ['v' => '', 't' => 's', 's' => 10],
            ['v' => 'TOTAL KESELURUHAN PERIODE', 't' => 's', 's' => 10],
            ['v' => '', 't' => 's', 's' => 10],
            ['v' => '', 't' => 's', 's' => 10],
            ['v' => $totalKg, 't' => 'n', 's' => 11],
            ['v' => $totalNilaiRp, 't' => 'n', 's' => 12],
        ];

        $sheetXml = self::buildSheetXml($rows, $headerRowIdx);
        $stylesXml = self::buildStylesXml();

        $zip->addFromString('[Content_Types].xml', self::contentTypesXml());
        $zip->addFromString('_rels/.rels', self::rootRelsXml());
        $zip->addFromString('xl/workbook.xml', self::workbookXml($sheetName));
        $zip->addFromString('xl/_rels/workbook.xml.rels', self::workbookRelsXml());
        $zip->addFromString('xl/styles.xml', $stylesXml);
        $zip->addFromString('xl/worksheets/sheet1.xml', $sheetXml);
        $zip->close();

        return $tmpPath;
    }

    private static function buildSheetXml(array $rows, int $headerRowIdx = 11): string
    {
        $cols = '<cols>'
            . '<col min="1" max="1" width="6" customWidth="1"/>'
            . '<col min="2" max="2" width="10" customWidth="1"/>'
            . '<col min="3" max="3" width="34" customWidth="1"/>'
            . '<col min="4" max="4" width="16" customWidth="1"/>'
            . '<col min="5" max="5" width="14" customWidth="1"/>'
            . '<col min="6" max="6" width="18" customWidth="1"/>'
            . '<col min="7" max="7" width="26" customWidth="1"/>'
            . '</cols>';

        $sheetData = '<sheetData>';
        foreach ($rows as $rIdx => $row) {
            $rNum = $rIdx + 1;
            $ht = $rNum === 1 ? ' ht="24" customHeight="1"' : ($rNum === $headerRowIdx ? ' ht="22" customHeight="1"' : '');
            $sheetData .= "<row r=\"{$rNum}\"{$ht}>";
            foreach ($row as $cIdx => $cell) {
                $colLetter = self::colName($cIdx);
                $ref = "{$colLetter}{$rNum}";
                $s = (int) ($cell['s'] ?? 0);
                if (($cell['t'] ?? 's') === 'n') {
                    $val = is_numeric($cell['v']) ? $cell['v'] : 0;
                    $sheetData .= "<c r=\"{$ref}\" s=\"{$s}\"><v>{$val}</v></c>";
                } else {
                    $txt = htmlspecialchars((string) ($cell['v'] ?? ''), ENT_XML1 | ENT_QUOTES, 'UTF-8');
                    $sheetData .= "<c r=\"{$ref}\" t=\"inlineStr\" s=\"{$s}\"><is><t>{$txt}</t></is></c>";
                }
            }
            $sheetData .= '</row>';
        }
        $sheetData .= '</sheetData>';

        return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            . '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            . '<sheetViews><sheetView workbookViewId="0"/></sheetViews>'
            . $cols
            . $sheetData
            . '</worksheet>';
    }

    private static function colName(int $index): string
    {
        $name = '';
        $i = $index;
        while ($i >= 0) {
            $name = chr(($i % 26) + 65) . $name;
            $i = intdiv($i, 26) - 1;
        }
        return $name;
    }

    private static function buildStylesXml(): string
    {
        return <<<'XML'
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <numFmts count="2">
    <numFmt numFmtId="164" formatCode="#,##0"/>
    <numFmt numFmtId="165" formatCode="#,##0.00"/>
  </numFmts>
  <fonts count="6">
    <font><sz val="11"/><name val="Calibri"/><color rgb="FF111827"/></font>
    <font><b/><sz val="14"/><name val="Calibri"/><color rgb="FF005E3F"/></font>
    <font><sz val="11"/><name val="Calibri"/><color rgb="FF414B45"/></font>
    <font><b/><sz val="11"/><name val="Calibri"/><color rgb="FFFFFFFF"/></font>
    <font><b/><sz val="11"/><name val="Calibri"/><color rgb="FF005E3F"/></font>
    <font><b/><sz val="11"/><name val="Calibri"/><color rgb="FF111827"/></font>
  </fonts>
  <fills count="4">
    <fill><patternFill patternType="none"/></fill>
    <fill><patternFill patternType="gray125"/></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FF005E3F"/></patternFill></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FFE8F7F1"/></patternFill></fill>
  </fills>
  <borders count="2">
    <border><left/><right/><top/><bottom/><diagonal/></border>
    <border>
      <left style="thin"><color rgb="FFD1D5DB"/></left>
      <right style="thin"><color rgb="FFD1D5DB"/></right>
      <top style="thin"><color rgb="FFD1D5DB"/></top>
      <bottom style="thin"><color rgb="FFD1D5DB"/></bottom>
      <diagonal/>
    </border>
  </borders>
  <cellStyleXfs count="1">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
  </cellStyleXfs>
  <cellXfs count="13">
    <!-- 0: Default -->
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <!-- 1: Title -->
    <xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0"/>
    <!-- 2: Subtitle -->
    <xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0"/>
    <!-- 3: Meta Label (bold) -->
    <xf numFmtId="0" fontId="5" fillId="0" borderId="0" xfId="0" applyFont="1"><alignment horizontal="left"/></xf>
    <!-- 4: Table Header -->
    <xf numFmtId="0" fontId="3" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
    <!-- 5: Table Text -->
    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>
    <!-- 6: Table Int (#,##0) -->
    <xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>
    <!-- 7: Table Decimal Kg (#,##0.00) -->
    <xf numFmtId="165" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>
    <!-- 8: Table Currency Rp (#,##0) -->
    <xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>
    <!-- 9: Table Center -->
    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
    <!-- 10: Total Label -->
    <xf numFmtId="0" fontId="4" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>
    <!-- 11: Total Kg -->
    <xf numFmtId="165" fontId="4" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>
    <!-- 12: Total Rp -->
    <xf numFmtId="164" fontId="4" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>
  </cellXfs>
</styleSheet>
XML;
    }

    private static function contentTypesXml(): string
    {
        return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            . '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            . '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            . '<Default Extension="xml" ContentType="application/xml"/>'
            . '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            . '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
            . '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
            . '</Types>';
    }

    private static function rootRelsXml(): string
    {
        return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            . '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            . '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
            . '</Relationships>';
    }

    private static function workbookXml(string $sheetName = 'Rekapitulasi DLH'): string
    {
        $safeName = htmlspecialchars($sheetName, ENT_XML1 | ENT_QUOTES, 'UTF-8');
        return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            . '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            . '<sheets><sheet name="' . $safeName . '" sheetId="1" r:id="rId1"/></sheets>'
            . '</workbook>';
    }

    private static function workbookRelsXml(): string
    {
        return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            . '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            . '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
            . '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
            . '</Relationships>';
    }
}

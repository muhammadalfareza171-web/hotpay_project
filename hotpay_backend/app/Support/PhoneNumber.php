<?php

namespace App\Support;

/** Normalisasi nomor HP Indonesia. Dipakai bersama oleh sisi customer, operator, dan Fonnte. */
class PhoneNumber
{
    /** Normalisasi ke format 62xxxxxxxxxx. */
    public static function normalize(string $phone): string
    {
        $clean = preg_replace('/[^0-9]/', '', $phone);

        if (str_starts_with($clean, '62')) {
            return $clean;
        }
        if (str_starts_with($clean, '0')) {
            return '62' . substr($clean, 1);
        }
        if (str_starts_with($clean, '8')) {
            return '62' . $clean;
        }

        return $clean;
    }

    /**
     * Semua bentuk penulisan yang mungkin tersimpan di database:
     * apa adanya, 62xxx, 08xxx, dan +62xxx.
     *
     * @return list<string>
     */
    public static function variants(string $raw): array
    {
        $p62 = self::normalize($raw);

        return array_values(array_unique([$raw, $p62, '0' . substr($p62, 2), '+' . $p62]));
    }
}

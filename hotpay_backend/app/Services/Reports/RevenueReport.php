<?php

namespace App\Services\Reports;

use App\Models\AppSetting;
use App\Models\Transaction;
use Carbon\CarbonImmutable;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * Agregasi pendapatan dari tabel `transactions` (status paid / processing / completed,
 * dihitung berdasarkan paid_at). Dikelompokkan di PHP agar portabel antar database.
 */
class RevenueReport
{
    public const PAID_STATUSES = ['paid', 'processing', 'completed'];

    private const DAYS = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];
    private const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    private const MONTHS_LONG = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

    public static function summary(): array
    {
        $now = CarbonImmutable::now();

        $sum = fn (CarbonImmutable $from, CarbonImmutable $to) => (int) round((float) Transaction::query()
            ->whereIn('status', self::PAID_STATUSES)
            ->whereBetween('paid_at', [$from, $to])
            ->sum('total_amount'));

        return [
            'today' => $sum($now->startOfDay(), $now->endOfDay()),
            'this_week' => $sum($now->startOfWeek(), $now->endOfWeek()),
            'this_month' => $sum($now->startOfMonth(), $now->endOfMonth()),
        ];
    }

    /** @return array<int, array<string, mixed>> indeks 0 = harian, 1 = mingguan, 2 = bulanan */
    public static function trends(): array
    {
        $now = CarbonImmutable::now();

        $from = $now->subMonths(5)->startOfMonth()->min($now->subDays(6)->startOfDay());
        $rows = Transaction::query()
            ->whereIn('status', self::PAID_STATUSES)
            ->where('paid_at', '>=', $from)
            ->get(['paid_at', 'total_amount'])
            ->map(fn ($t) => ['at' => CarbonImmutable::parse($t->paid_at), 'amount' => (float) $t->total_amount]);

        return [
            0 => self::daily($rows, $now),
            1 => self::weekly($rows, $now),
            2 => self::monthly($rows, $now),
        ];
    }

    private static function daily(Collection $rows, CarbonImmutable $now): array
    {
        $labels = [];
        $values = [];
        for ($i = 6; $i >= 0; $i--) {
            $day = $now->subDays($i);
            $labels[] = self::DAYS[$day->dayOfWeek];
            $values[] = (int) round($rows->filter(fn ($r) => $r['at']->isSameDay($day))->sum('amount'));
        }

        return self::pack('7 Hari Terakhir', $labels, $values, '/hari', end($values), 'daily');
    }

    private static function weekly(Collection $rows, CarbonImmutable $now): array
    {
        $start = $now->startOfMonth();
        $weeks = (int) ceil($now->daysInMonth / 7);
        $labels = [];
        $values = [];

        for ($w = 0; $w < $weeks; $w++) {
            $from = $start->addDays($w * 7)->startOfDay();
            $to = $from->addDays(6)->endOfDay()->min($now->endOfMonth());
            $labels[] = 'Mgg ' . ($w + 1);
            $values[] = (int) round($rows->filter(fn ($r) => $r['at']->between($from, $to))->sum('amount'));
        }

        $currentIdx = min($weeks - 1, intdiv($now->day - 1, 7));

        return self::pack('Bulan ' . self::MONTHS_LONG[$now->month - 1] . ' ' . $now->year, $labels, $values, '/mgg', $values[$currentIdx] ?? 0, 'weekly', $currentIdx);
    }

    private static function monthly(Collection $rows, CarbonImmutable $now): array
    {
        $labels = [];
        $values = [];
        for ($i = 5; $i >= 0; $i--) {
            $m = $now->subMonths($i);
            $labels[] = self::MONTHS[$m->month - 1];
            $values[] = (int) round($rows->filter(fn ($r) => $r['at']->isSameMonth($m))->sum('amount'));
        }

        return self::pack('6 Bulan Terakhir', $labels, $values, '/bln', end($values), 'monthly');
    }

    private static function pack(string $title, array $labels, array $values, string $unit, int $current, string $period, ?int $currentIndex = null): array
    {
        $max = max($values) ?: 0;
        $peakIdx = $max > 0 ? array_search($max, $values, true) : null;

        return [
            'title' => $title,
            'labels' => $labels,
            'values' => $values,
            'average' => $values ? (int) round(array_sum($values) / count($values)) : 0,
            'unit' => $unit,
            'peak' => $peakIdx === null ? null : ['label' => $labels[$peakIdx], 'value' => $max],
            'current' => $current,
            'current_index' => $currentIndex ?? max(0, count($values) - 1), // batang periode berjalan
            // diatur operator dari aplikasi (tabel app_settings); bila kosong memakai config/.env
            'target' => (int) AppSetting::get("revenue_target_{$period}", (string) config("operator.revenue_targets.{$period}", 0)),
        ];
    }

    /** Total pendapatan (transaksi dibayar) pada bulan dari [$ref]. */
    public static function monthRevenue(CarbonImmutable $ref): int
    {
        return (int) round((float) Transaction::query()
            ->whereIn('status', self::PAID_STATUSES)
            ->whereBetween('paid_at', [$ref->startOfMonth(), $ref->endOfMonth()])
            ->sum('total_amount'));
    }

    /** Menu terlaris berdasarkan pendapatan; [$from]/[$to] membatasi waktu bayar (null = semua waktu). */
    public static function topProducts(int $limit = 5, ?CarbonImmutable $from = null, ?CarbonImmutable $to = null): Collection
    {
        return DB::table('transaction_items')
            ->join('transactions', 'transaction_items.transaction_id', '=', 'transactions.transaction_id')
            ->join('products', 'transaction_items.product_id', '=', 'products.product_id')
            ->whereIn('transactions.status', self::PAID_STATUSES)
            ->when($from && $to, fn ($q) => $q->whereBetween('transactions.paid_at', [$from, $to]))
            ->select(
                'products.product_id',
                'products.product_name',
                'products.price',
                'products.image_url',
                DB::raw('SUM(transaction_items.quantity) as total_sold'),
                DB::raw('SUM(transaction_items.subtotal) as total_revenue')
            )
            ->groupBy('products.product_id', 'products.product_name', 'products.price', 'products.image_url')
            ->orderByDesc('total_revenue')
            ->limit($limit)
            ->get();
    }
}

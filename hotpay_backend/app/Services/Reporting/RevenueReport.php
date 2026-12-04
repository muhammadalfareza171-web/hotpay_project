<?php

namespace App\Services\Reporting;

use Carbon\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Laporan pendapatan dari tabel transactions (hanya yang sudah dibayar).
 * Semua angka dalam rupiah (integer); pemformatan dilakukan aplikasi.
 */
class RevenueReport
{
    public const PAID = ['paid', 'processing', 'completed'];

    /** @return array{today:int, this_week:int, this_month:int} */
    public function totals(): array
    {
        return [
            'today' => $this->sumBetween(now()->startOfDay(), now()->endOfDay()),
            'this_week' => $this->sumBetween(now()->startOfWeek(), now()->endOfWeek()),
            'this_month' => $this->sumBetween(now()->startOfMonth(), now()->endOfMonth()),
        ];
    }

    public function transactionCountToday(): int
    {
        return (int) DB::table('transactions')
            ->whereIn('status', self::PAID)
            ->whereBetween('paid_at', [now()->startOfDay(), now()->endOfDay()])
            ->count();
    }

    /**
     * Seri tren untuk grafik.
     *
     * @param 'day'|'week'|'month' $period
     * @return array{current_index:int,period:string,title:string,labels:array<int,string>,values:array<int,int>,avg:int,avg_unit:string,peak_label:string,peak_value:int,current:int}
     */
    public function series(string $period): array
    {
        return match ($period) {
            'week' => $this->weekly(),
            'month' => $this->monthly(),
            default => $this->daily(),
        };
    }

    /** @return array<string, array> */
    public function allSeries(): array
    {
        return ['day' => $this->daily(), 'week' => $this->weekly(), 'month' => $this->monthly()];
    }

    protected function daily(): array
    {
        $start = now()->subDays(6)->startOfDay();
        $rows = $this->paidRows($start, now()->endOfDay());

        $labels = $values = [];
        for ($i = 0; $i < 7; $i++) {
            $day = $start->copy()->addDays($i);
            $labels[] = ucfirst($day->locale('id')->isoFormat('ddd'));
            $values[] = (int) $rows->filter(fn ($r) => $r['at']->isSameDay($day))->sum('amount');
        }

        return $this->pack('day', '7 Hari Terakhir', $labels, $values, '/hari');
    }

    protected function weekly(): array
    {
        $start = now()->startOfMonth();
        $rows = $this->paidRows($start, now()->endOfMonth());
        $weeks = (int) ceil($start->daysInMonth / 7);

        $labels = $values = [];
        for ($w = 1; $w <= $weeks; $w++) {
            $labels[] = "Mgg {$w}";
            $values[] = (int) $rows->filter(fn ($r) => (int) ceil($r['at']->day / 7) === $w)->sum('amount');
        }

        $title = 'Bulan ' . ucfirst(now()->locale('id')->isoFormat('MMMM YYYY'));

        return $this->pack('week', $title, $labels, $values, '/mgg', (int) ceil(now()->day / 7) - 1);
    }

    protected function monthly(): array
    {
        $start = now()->subMonths(5)->startOfMonth();
        $rows = $this->paidRows($start, now()->endOfMonth());

        $labels = $values = [];
        for ($i = 0; $i < 6; $i++) {
            $m = $start->copy()->addMonths($i);
            $labels[] = ucfirst($m->locale('id')->isoFormat('MMM'));
            $values[] = (int) $rows->filter(fn ($r) => $r['at']->isSameMonth($m))->sum('amount');
        }

        return $this->pack('month', '6 Bulan Terakhir', $labels, $values, '/bln');
    }

    protected function pack(string $period, string $title, array $labels, array $values, string $unit, ?int $currentIndex = null): array
    {
        $count = max(1, count($values));
        $peakIdx = $values ? array_search(max($values), $values, true) : 0;
        $current = $values[$currentIndex ?? ($count - 1)] ?? 0;

        return [
            'period' => $period,
            'title' => $title,
            'labels' => $labels,
            'values' => $values,
            'avg' => (int) round(array_sum($values) / $count),
            'avg_unit' => $unit,
            'peak_label' => max($values ?: [0]) > 0 ? ($labels[$peakIdx] ?? '-') : '-',
            'peak_value' => (int) max($values ?: [0]),
            'current' => (int) $current,
            'current_index' => $currentIndex ?? ($count - 1),
        ];
    }

    protected function sumBetween(Carbon $from, Carbon $to): int
    {
        return (int) round((float) DB::table('transactions')
            ->whereIn('status', self::PAID)
            ->whereBetween('paid_at', [$from, $to])
            ->sum('total_amount'));
    }

    /** @return \Illuminate\Support\Collection<int, array{at:Carbon, amount:float}> */
    protected function paidRows(Carbon $from, Carbon $to)
    {
        return DB::table('transactions')
            ->whereIn('status', self::PAID)
            ->whereBetween('paid_at', [$from, $to])
            ->get(['paid_at', 'total_amount'])
            ->map(fn ($r) => ['at' => Carbon::parse($r->paid_at), 'amount' => (float) $r->total_amount]);
    }
}

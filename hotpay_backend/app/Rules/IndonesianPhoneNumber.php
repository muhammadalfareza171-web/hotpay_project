<?php

namespace App\Rules;

use Closure;
use Illuminate\Contracts\Validation\ValidationRule;

class IndonesianPhoneNumber implements ValidationRule
{
    /**
     * Run the validation rule.
     */
    public function validate(string $attribute, mixed $value, Closure $fail): void
    {
        $clean = preg_replace('/[^0-9]/', '', (string) $value);

        // Valid Indonesian phone format: 08xxx, 628xxx, 8xxx with length 9 to 15
        if (empty($clean) || strlen($clean) < 9 || strlen($clean) > 15) {
            $fail('Nomor WhatsApp / HP tidak valid.');
            return;
        }

        if (!str_starts_with($clean, '08') && !str_starts_with($clean, '628') && !str_starts_with($clean, '8')) {
            $fail('Nomor WhatsApp harus berawalan 08, 628, atau 8.');
        }
    }
}

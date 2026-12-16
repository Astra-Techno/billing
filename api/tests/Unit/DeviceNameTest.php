<?php

namespace Tests\Unit;

use App\Core\Auth;
use PHPUnit\Framework\TestCase;

class DeviceNameTest extends TestCase
{
    public function test_missing_or_blank_names_stay_web(): void
    {
        $this->assertSame('web', Auth::deviceName(null));
        $this->assertSame('web', Auth::deviceName(''));
        $this->assertSame('web', Auth::deviceName("  \n\t "));
        $this->assertSame('web', Auth::deviceName(['phone']));
    }

    public function test_names_are_cleaned_and_kept_short(): void
    {
        $this->assertSame('Samsung SM-A155F', Auth::deviceName("  Samsung\nSM-A155F\t"));
        $this->assertSame(60, mb_strlen(Auth::deviceName(str_repeat('ஆ', 80))));
        $this->assertSame('Redmi Note 13', Auth::deviceName("Redmi\x00 Note\x7F 13"));
    }
}

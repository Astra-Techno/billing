<?php

namespace Tests\Unit;

use App\Task\Invite;
use PHPUnit\Framework\TestCase;

class InviteAcceptTest extends TestCase
{
    private function user(string $password): object
    {
        return (object)['id' => 7, 'password' => password_hash($password, PASSWORD_BCRYPT)];
    }

    public function test_existing_account_needs_its_own_password(): void
    {
        $user = $this->user('right-password');
        $this->assertTrue(Invite::passwordMatches($user, ['password' => 'right-password']));
        $this->assertFalse(Invite::passwordMatches($user, ['password' => 'wrong-password']));
    }

    public function test_missing_or_odd_password_never_matches(): void
    {
        $user = $this->user('right-password');
        $this->assertFalse(Invite::passwordMatches($user, []));
        $this->assertFalse(Invite::passwordMatches($user, ['password' => '']));
        $this->assertFalse(Invite::passwordMatches($user, ['password' => ['right-password']]));
        $this->assertFalse(Invite::passwordMatches((object)['id' => 7], ['password' => 'x']));
    }

    public function test_accept_checks_the_password_before_signing_in(): void
    {
        $src = file_get_contents(__DIR__ . '/../../app/Task/Invite.php');
        $check = strpos($src, 'self::passwordMatches($existingUser, $input)');
        $token = strpos($src, 'AuthCore::createToken(');
        $this->assertNotFalse($check);
        $this->assertLessThan($token, $check);
    }
}

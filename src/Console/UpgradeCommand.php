<?php

declare(strict_types=1);

namespace Rointa\Installer\Console;

/**
 * php artisan rointa:upgrade [options]: install.sh --upgrade for this host. Its side, mode, app and organization come
 * from its .rointa-install record (else composer.json); the release is asked again, then installed over.
 */
final class UpgradeCommand extends InstallCommand
{
    protected $signature = 'rointa:upgrade';

    protected $description = 'Upgrade the estate app on this host to a new release: install.sh --upgrade, every option passed';

    protected function scriptOptions(): array
    {
        return ['--upgrade'];
    }
}

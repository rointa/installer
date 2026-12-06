<?php

declare(strict_types=1);

namespace Rointa\Installer;

use Illuminate\Support\ServiceProvider;
use Rointa\Installer\Console\InstallCommand;
use Rointa\Installer\Console\UpgradeCommand;

/** The installer's two artisan commands, on the console only: both run install.sh (bash) for this host. */
final class InstallerServiceProvider extends ServiceProvider
{
    public function boot(): void
    {
        if ($this->app->runningInConsole()) {
            $this->commands([InstallCommand::class, UpgradeCommand::class]);
        }
    }
}

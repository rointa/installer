<?php

declare(strict_types=1);

namespace Rointa\Installer\Console;

use Illuminate\Console\Command;
use Rointa\Installer\ScriptRunner;
use Symfony\Component\Console\Input\ArgvInput;

/**
 * php artisan rointa:install <app> [options]: install.sh for this host (--host is this app's folder). Every option is
 * the script's, passed as given (bash install.sh --help); .env pairs as --set=KEY=VALUE, since artisan takes every
 * option starting with --env as its own environment.
 */
class InstallCommand extends Command
{
    protected $signature = 'rointa:install';

    protected $description = 'Install an estate app on this host: install.sh, every option passed (--set=KEY=VALUE for .env pairs; options: bash vendor/rointa/installer/install.sh --help)';

    /** The script's own options this command adds (rointa:upgrade: --upgrade). */
    protected function scriptOptions(): array
    {
        return [];
    }

    protected function configure(): void
    {
        parent::configure();
        // The script's options are its own: nothing here checks them.
        $this->ignoreValidationErrors();
    }

    public function handle(ScriptRunner $runner): int
    {
        $arguments = $this->passed();

        foreach ($arguments as $argument) {
            if ($argument === '--host' || str_starts_with($argument, '--host=')) {
                $this->components->error('The host is this app ('.base_path().'): no --host here (another folder: bash install.sh <app> <folder>)');

                return self::INVALID;
            }
        }

        return $runner->run(
            [...$this->scriptOptions(), '--host='.base_path(), ...$arguments],
            base_path(),
            'php artisan '.$this->getName(),
            fn (string $line) => $this->components->error($line),
        );
    }

    /** @return list<string> the command line's words after the command's name, as typed */
    private function passed(): array
    {
        if ($this->input instanceof ArgvInput && method_exists($this->input, 'getRawTokens')) {
            return array_values($this->input->getRawTokens(true));
        }

        $argv = array_values((array) ($_SERVER['argv'] ?? []));
        $at = array_search($this->getName(), $argv, true);

        return $at === false ? [] : array_slice($argv, $at + 1);
    }
}

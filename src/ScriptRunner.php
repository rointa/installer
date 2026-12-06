<?php

declare(strict_types=1);

namespace Rointa\Installer;

use Dotenv\Dotenv;

/**
 * install.sh, run with bash for a host, the terminal handed over as it is (its questions read /dev/tty).
 *
 * - The script runs from a copy in the system's temporary folder: the install's composer update replaces vendor/, this
 *   package's folder included, while bash still reads the file.
 * - Its environment is this process' without the host's .env values (Laravel puts them in the environment, and artisan
 *   prefers the environment to the .env the script writes), and says how it was run (ROINTA_INSTALLER_COMMAND) and
 *   where the script lives (ROINTA_INSTALLER_SOURCE: in a dev estate, a path repository's symlink to it).
 * - bash: ROINTA_BASH, else on Windows Git's (Git Bash: never System32's, which is WSL), else /bin/bash.
 */
class ScriptRunner
{
    public function __construct(private readonly ?string $script = null) {}

    /**
     * @param  list<string>  $arguments  the script's
     * @param  \Closure(string): void  $error
     * @return int the script's exit code
     */
    public function run(array $arguments, string $host, string $command, \Closure $error): int
    {
        $source = $this->script ?? dirname(__DIR__).'/install.sh';
        $bash = $this->bash();

        if ($bash === null) {
            $error('No bash: install Git for Windows (Git Bash), or set ROINTA_BASH to a bash.exe');

            return 1;
        }
        if (! is_file($source)) {
            $error("No installer script at {$source}");

            return 1;
        }

        $folder = sys_get_temp_dir().DIRECTORY_SEPARATOR.'rointa-installer-'.bin2hex(random_bytes(6));
        if (! @mkdir($folder, 0700) || ! copy($source, $folder.'/install.sh')) {
            $error("Could not copy the installer to {$folder}");

            return 1;
        }

        try {
            $process = proc_open(
                [$bash, $folder.'/install.sh', ...$arguments],
                [0 => STDIN, 1 => STDOUT, 2 => STDERR],
                $pipes,
                $host,
                $this->environment($host, $command, (string) realpath($source)),
            );

            return is_resource($process) ? proc_close($process) : 1;
        } finally {
            @unlink($folder.'/install.sh');
            @rmdir($folder);
        }
    }

    /** @return array<string, string> */
    public function environment(string $host, string $command, string $source): array
    {
        $environment = getenv();
        $dotenv = is_file($host.'/.env') ? (string) file_get_contents($host.'/.env') : '';

        foreach (array_keys($dotenv === '' ? [] : Dotenv::parse($dotenv)) as $key) {
            unset($environment[$key]);
        }
        // Symfony's console sets it for this process: not the script's artisan calls'.
        unset($environment['SHELL_VERBOSITY']);

        return [...$environment, 'ROINTA_INSTALLER_COMMAND' => $command, 'ROINTA_INSTALLER_SOURCE' => $source];
    }

    public function bash(): ?string
    {
        $given = getenv('ROINTA_BASH');
        if (is_string($given) && $given !== '') {
            return $given;
        }
        if (PHP_OS_FAMILY !== 'Windows') {
            return is_file('/bin/bash') ? '/bin/bash' : 'bash';
        }

        $candidates = [];
        foreach (['ProgramFiles', 'ProgramFiles(x86)', 'ProgramW6432'] as $root) {
            if (is_string($folder = getenv($root)) && $folder !== '') {
                $candidates[] = $folder.'\\Git\\bin\\bash.exe';
            }
        }
        if (is_string($local = getenv('LOCALAPPDATA')) && $local !== '') {
            $candidates[] = $local.'\\Programs\\Git\\bin\\bash.exe';
        }
        // Git on the PATH (…\Git\cmd\git.exe): its bin\bash.exe.
        foreach (explode(PATH_SEPARATOR, (string) getenv('PATH')) as $folder) {
            if ($folder !== '' && is_file($folder.'\\git.exe')) {
                $candidates[] = dirname($folder).'\\bin\\bash.exe';
            }
        }

        foreach ($candidates as $candidate) {
            if (is_file($candidate)) {
                return $candidate;
            }
        }

        return null;
    }
}

<?php

use StaticPHP\Attribute\Package\BeforeStage;
use StaticPHP\Config\PackageConfig;
use StaticPHP\Registry\PackageLoader;
use StaticPHP\Util\FileSystem;

// Keep the upstream libjpeg dependencies and add the missing zlib dependency on Linux.
$config = PackageConfig::get('libjpeg');
$dependencies = $config['depends@linux'] ?? $config['depends@unix'] ?? $config['depends'] ?? [];
$config['depends@linux'] = array_values(array_unique([...$dependencies, 'zlib']));
PackageConfig::loadFromArray(['libjpeg' => $config], 'core');

final class FrankenBuilderPatches
{
    #[BeforeStage('php', 'buildconfForUnix', 'ext-xhprof')]
    public function patchXhprof(): void
    {
        // Zend already defines _tsrm_ls_cache for statically linked extensions.
        $dir = PackageLoader::getPackage('ext-xhprof')->getBuildDir();
        FileSystem::replaceFileRegex(
            "$dir/xhprof.c",
            '/#ifdef ZTS(?=\s+ZEND_TSRMLS_CACHE_DEFINE\(\))/',
            '#if defined(ZTS) && defined(COMPILE_DL_XHPROF)'
        );
    }
}

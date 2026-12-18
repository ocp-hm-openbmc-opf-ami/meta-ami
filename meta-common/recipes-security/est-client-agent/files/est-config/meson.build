project(
    'est-config-daemon',
    'cpp',
    version: '1.0',
    default_options: [
        'cpp_std=c++23',
        'warning_level=3',
    ],
    meson_version: '>=1.1.1',
)

sdbusplus_dep = dependency('sdbusplus')
boost_dep = dependency('boost', required: false)
openssl_dep = dependency('openssl')

executable(
    'est-config-daemon',
    [
        'est-config.cpp',
    ],
    dependencies: [
        sdbusplus_dep,
        boost_dep,
        openssl_dep,
    ],
    install: true,
    install_dir: get_option('bindir'),
)

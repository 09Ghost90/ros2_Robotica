from setuptools import setup

pacote = 'plotter_control'

setup(
    name=pacote,
    version='0.1.0',
    packages=[pacote],
    data_files=[
        ('share/ament_index/resource_index/packages', ['resource/' + pacote]),
        ('share/' + pacote, ['package.xml']),
    ],
    install_requires=['setuptools'],
    zip_safe=True,
    maintainer='Bruno',
    maintainer_email='bruno@todo.todo',
    description='Plotter SCARA 2R: trajetória, cinemática inversa e referências para o ESP32.',
    license='MIT',
    tests_require=['pytest'],
    entry_points={
        'console_scripts': [
            'planejador = plotter_control.planejador:main',
            'exportar_juntas = plotter_control.cinematica:main',
        ],
    },
)

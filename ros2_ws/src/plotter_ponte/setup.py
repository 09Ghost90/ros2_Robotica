from glob import glob
from setuptools import setup

pacote = 'plotter_ponte'

setup(
    name=pacote,
    version='0.1.0',
    packages=[pacote],
    data_files=[
        ('share/ament_index/resource_index/packages', ['resource/' + pacote]),
        ('share/' + pacote, ['package.xml']),
        ('share/' + pacote + '/launch', glob('launch/*.py')),
        ('share/' + pacote + '/urdf', glob('urdf/*.urdf') + glob('urdf/*.rviz')),
        ('share/' + pacote + '/urdf/meshes', glob('urdf/meshes/*.stl')),
    ],
    install_requires=['setuptools'],
    zip_safe=True,
    maintainer='Bruno',
    maintainer_email='bruno@todo.todo',
    description='Ponte ROS 2 transparente entre o drawing e o ESP32 (TCP)',
    license='MIT',
    entry_points={
        'console_scripts': [
            'ponte_drawing = plotter_ponte.ponte_drawing:main',
            'ponte_esp = plotter_ponte.ponte_esp:main',
            'esp_falso = plotter_ponte.esp_falso:main',
            'cliente_teste = plotter_ponte.cliente_teste:main',
            'replay_logs = plotter_ponte.replay_logs:main',
        ],
    },
)

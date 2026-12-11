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
            'replay_logs = plotter_ponte.replay_logs:main',
            'estado_robo = plotter_ponte.estado_robo:main',
            'rastro_caneta = plotter_ponte.rastro_caneta:main',
        ],
    },
)

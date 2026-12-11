"""Robô ao vivo no RViz: estado_robo + robot_state_publisher + RViz.
Pode rodar junto com o ponte.launch.py, mas não com o replay.launch.py
(os dois publicam /joint_states).

  ros2 launch plotter_ponte ao_vivo.launch.py
  ros2 launch plotter_ponte ao_vivo.launch.py porta:=13417 ip_esp:=192.168.0.2
"""
import os

from ament_index_python.packages import get_package_share_directory
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument
from launch.substitutions import LaunchConfiguration
from launch_ros.actions import Node
from launch_ros.parameter_descriptions import ParameterValue


def generate_launch_description():
    share = get_package_share_directory('plotter_ponte')
    with open(os.path.join(share, 'urdf', 'plotter.urdf')) as f:
        urdf = f.read()

    return LaunchDescription([
        DeclareLaunchArgument('porta', default_value='13417'),
        DeclareLaunchArgument('ip_esp', default_value=''),
        Node(package='plotter_ponte', executable='estado_robo', output='screen',
             parameters=[{
                 'porta': ParameterValue(LaunchConfiguration('porta'), value_type=int),
                 'ip_esp': ParameterValue(LaunchConfiguration('ip_esp'), value_type=str),
             }]),
        Node(package='plotter_ponte', executable='rastro_caneta', output='screen'),
        Node(package='robot_state_publisher', executable='robot_state_publisher',
             parameters=[{'robot_description': urdf}]),
        Node(package='rviz2', executable='rviz2', output='screen',
             arguments=['-d', os.path.join(share, 'urdf', 'plotter.rviz')]),
    ])

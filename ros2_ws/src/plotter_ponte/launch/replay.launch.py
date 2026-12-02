"""Replay no RViz: replay_logs + robot_state_publisher + RViz.
Rode junto com o ponte.launch.py (em outro terminal).

  ros2 launch plotter_ponte replay.launch.py
  ros2 launch plotter_ponte replay.launch.py velocidade:=2.0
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
        DeclareLaunchArgument('velocidade', default_value='1.0'),
        Node(package='plotter_ponte', executable='replay_logs', output='screen',
             parameters=[{'velocidade': ParameterValue(LaunchConfiguration('velocidade'),
                                                       value_type=float)}]),
        Node(package='robot_state_publisher', executable='robot_state_publisher',
             parameters=[{'robot_description': urdf}]),
        Node(package='rviz2', executable='rviz2', output='screen',
             arguments=['-d', os.path.join(share, 'urdf', 'plotter.rviz')]),
    ])

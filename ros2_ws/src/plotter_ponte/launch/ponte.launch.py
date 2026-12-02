"""Sobe as duas pontes.

  ros2 launch plotter_ponte ponte.launch.py ip_esp:=192.168.0.6                 # robô real
  ros2 launch plotter_ponte ponte.launch.py ip_esp:=127.0.0.1 porta_esp:=13416  # com o esp_falso
"""
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument
from launch.substitutions import LaunchConfiguration
from launch_ros.actions import Node
from launch_ros.parameter_descriptions import ParameterValue


def generate_launch_description():
    return LaunchDescription([
        DeclareLaunchArgument('ip_esp', default_value='192.168.0.6'),
        DeclareLaunchArgument('porta_esp', default_value='13415'),

        Node(package='plotter_ponte', executable='ponte_drawing', output='screen'),
        Node(package='plotter_ponte', executable='ponte_esp', output='screen',
             parameters=[{
                 'ip_esp': ParameterValue(LaunchConfiguration('ip_esp'), value_type=str),
                 'porta_esp': ParameterValue(LaunchConfiguration('porta_esp'), value_type=int),
             }]),
    ])

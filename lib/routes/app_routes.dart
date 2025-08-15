import 'package:flutter/material.dart';
import 'package:bachelorproject/views/mainview/table_page.dart';
import 'package:bachelorproject/views/statistics/statistics_page.dart';

import '../views/login/login_page.dart';

class AppRoutes {
  static const table = '/';
  static const statistics = '/statistics';
  static const String login = '/login';

  static Map<String, WidgetBuilder> routes = {
    table: (context) => const TablePage(),
    statistics: (context) => const StatisticsPage(),
    login: (context) => const LoginPage(),
  };
}

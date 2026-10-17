import 'package:flutter/material.dart';

import 'screens/account_screen.dart';
import 'screens/login_screen.dart';

Future<void> openLoginScreen(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const LoginScreen()));

Future<void> openAccountScreen(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const AccountScreen()));
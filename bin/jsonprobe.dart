import 'dart:io';

import 'package:jsonprobe/jsonprobe.dart';

Future<void> main(List<String> args) async {
  exitCode = await runCli(args);
}

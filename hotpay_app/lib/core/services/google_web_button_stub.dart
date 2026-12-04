import 'package:flutter/widgets.dart';

/// Platform non-web: tidak ada tombol resmi Google.
Widget renderGoogleWebButton({bool signUp = false, double width = 280}) =>
    const SizedBox.shrink();

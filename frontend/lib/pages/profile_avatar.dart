import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

//Written by Vincent Nguyen 
//Uses photo for pfp, if there isnt a photo it will use first letter of the name
class ProfileAvatar extends StatelessWidget {
  final String? imageUrl;
  final String? initial;
  final double radius;

  const ProfileAvatar({
    super.key,
    this.imageUrl,
    this.initial,
    this.radius = 20,
  });

  @override
  Widget build(BuildContext context) {
    String tempUrl = '';
    if(imageUrl != null){
      tempUrl = imageUrl!;
    }

    ImageProvider? image;
    Widget? child;

    if(tempUrl.isNotEmpty){
      image = NetworkImage(tempUrl);
    }
    else if (initial != null && initial!.isNotEmpty){
      child = Text(
        initial!,
        style: TextStyle(
          fontSize: radius * 0.8,
          fontWeight: FontWeight.w600,
          color: AppTheme.seed,
        ),
      );
    }
    else{
      child = Icon(Icons.person, size: radius, color: AppTheme.seed);
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppTheme.seed.withOpacity(0.15),
      backgroundImage: image,
      child: child,
    );
  }
}
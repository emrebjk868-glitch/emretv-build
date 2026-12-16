part of 'main_tv.dart';

// Diske onbellekli ag gorseli (Image.network ile ayni parametreler)
Widget tvNet(String url,
    {Key? key,
    BoxFit? fit,
    int? cacheWidth,
    FilterQuality filterQuality = FilterQuality.low,
    bool gaplessPlayback = false,
    double? width,
    double? height,
    AlignmentGeometry alignment = Alignment.center,
    ImageErrorWidgetBuilder? errorBuilder,
    ImageLoadingBuilder? loadingBuilder}) {
  ImageProvider p = CachedNetworkImageProvider(url);
  if (cacheWidth != null) p = ResizeImage(p, width: cacheWidth);
  return Image(
      key: key,
      image: p,
      fit: fit,
      filterQuality: filterQuality,
      gaplessPlayback: gaplessPlayback,
      width: width,
      height: height,
      alignment: alignment,
      errorBuilder: errorBuilder,
      loadingBuilder: loadingBuilder);
}

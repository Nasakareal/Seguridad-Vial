import 'package:material_ui/material_ui.dart';

import '../../../widgets/photo_viewer.dart';
import '../../../widgets/safe_network_image.dart';

class PhotosStrip extends StatelessWidget {
  final List<String> urls;
  final String titlePrefix;
  const PhotosStrip({
    super.key,
    required this.urls,
    this.titlePrefix = 'Foto de vehículo',
  });

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: 72,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: urls.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, i) {
            final u = urls[i];
            return ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                aspectRatio: 1,
                child: InkWell(
                  onTap: () => showPhotoViewer(
                    context: context,
                    title: '$titlePrefix ${i + 1}',
                    photoUrl: u,
                  ),
                  child: SafeNetworkImage(
                    u,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: Colors.grey.shade200,
                      child: const Icon(Icons.broken_image),
                    ),
                    loadingBuilder: (context, progress) {
                      return Container(
                        color: Colors.grey.shade200,
                        alignment: Alignment.center,
                        child: const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

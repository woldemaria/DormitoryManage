import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/network/api_client.dart';

class ProfileAvatar extends StatefulWidget {
  final String label;
  final String? avatarUrl;
  final ApiClient? apiClient;
  final String uploadPath;
  final String fieldName;
  final double size;
  final ValueChanged<String>? onUploaded;

  const ProfileAvatar({
    super.key,
    required this.label,
    this.avatarUrl,
    this.apiClient,
    this.uploadPath = '/students/me/photo',
    this.fieldName = 'photo',
    this.size = 60,
    this.onUploaded,
  });

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar> {
  final ImagePicker _picker = ImagePicker();
  bool _uploading = false;
  String? _uploadedUrl;
  Uint8List? _previewBytes;

  String _initials(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return 'U';
    final local = clean.contains('@') ? clean.split('@').first : clean;
    final parts = local
        .split(RegExp(r'[._\-+ ]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String _resolveUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final base = widget.apiClient?.dio.options.baseUrl ?? '';
    if (base.isEmpty) return trimmed;
    final cleanBase = base.endsWith('/')
        ? base.substring(0, base.length - 1)
        : base;
    final cleanPath = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return '$cleanBase$cleanPath';
  }

  void _openViewer(String resolvedUrl) {
    if (_previewBytes == null && resolvedUrl.isEmpty) return;

    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            SizedBox(
              width: 360,
              height: 360,
              child: Center(
                child: _previewBytes != null
                    ? Image.memory(_previewBytes!, fit: BoxFit.contain)
                    : Image.network(
                        resolvedUrl,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.broken_image_rounded,
                          color: Colors.white70,
                          size: 48,
                        ),
                      ),
              ),
            ),
            IconButton(
              onPressed: () => Navigator.of(ctx).pop(),
              icon: const Icon(Icons.close_rounded, color: Colors.white),
              tooltip: 'Close',
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndUpload() async {
    final client = widget.apiClient;
    if (client == null || _uploading) return;

    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1024,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    setState(() {
      _previewBytes = bytes;
      _uploading = true;
    });

    try {
      final form = FormData.fromMap({
        widget.fieldName: MultipartFile.fromBytes(bytes, filename: file.name),
      });

      final res = await client.dio.post(widget.uploadPath, data: form);
      final raw = res.data;
      final map = raw is Map && raw['data'] is Map ? raw['data'] as Map : raw;
      final url = map is Map
          ? (map['photoUrl'] ??
                    map['photo_url'] ??
                    map['avatarUrl'] ??
                    map['avatar_url'] ??
                    map['url'])
                ?.toString()
          : null;

      if (!mounted) return;
      if (url != null && url.trim().isNotEmpty) {
        setState(() => _uploadedUrl = url.trim());
        widget.onUploaded?.call(url.trim());
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profile photo updated')));
    } on DioException catch (e) {
      if (!mounted) return;
      final msg =
          e.response?.data is Map &&
              (e.response!.data as Map)['message'] != null
          ? (e.response!.data as Map)['message'].toString()
          : (e.message ?? 'Upload failed');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final resolvedUrl = _resolveUrl(_uploadedUrl ?? widget.avatarUrl ?? '');
    final canView = _previewBytes != null || resolvedUrl.isNotEmpty;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: canView ? () => _openViewer(resolvedUrl) : null,
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: ClipOval(
              child: _uploading
                  ? ColoredBox(
                      color: scheme.primary,
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: scheme.onPrimary,
                          ),
                        ),
                      ),
                    )
                  : _previewBytes != null
                  ? Image.memory(_previewBytes!, fit: BoxFit.cover)
                  : resolvedUrl.isNotEmpty
                  ? Image.network(
                      resolvedUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _fallback(scheme),
                    )
                  : _fallback(scheme),
            ),
          ),
        ),
        if (widget.apiClient != null)
          Positioned(
            right: -2,
            bottom: -2,
            child: Material(
              color: scheme.surface,
              shape: const CircleBorder(),
              elevation: 1,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _uploading ? null : _pickAndUpload,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Icon(
                    Icons.camera_alt_rounded,
                    size: 15,
                    color: scheme.primary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _fallback(ColorScheme scheme) {
    return ColoredBox(
      color: scheme.primary,
      child: Center(
        child: Text(
          _initials(widget.label),
          style: TextStyle(
            color: scheme.onPrimary,
            fontSize: widget.size * 0.34,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

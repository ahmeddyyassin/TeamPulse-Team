import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/models/proof_of_work.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../data/proof_repository.dart';
import '../state/proof_map_controller.dart';

/// Work area D (see ARCHITECTURE.md section 9).
///
/// Google Map with a marker for each proof of work in one project. Without
/// a Maps key (android/local.properties) the map shows blank, which is
/// expected for developers who don't work on maps.
class ProofMapScreen extends StatelessWidget {
  const ProofMapScreen({super.key, required this.projectId, this.repository});

  final String projectId;

  /// Tests pass a fake; the app uses the real repository.
  final ProofRepository? repository;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => ProofMapController(
        repository: repository ??
            ProofRepository(
              context.read<SupabaseService>().client,
              context.read<StorageService>(),
            ),
        projectId: projectId,
      )..load(),
      child: const _ProofMapView(),
    );
  }
}

class _ProofMapView extends StatelessWidget {
  const _ProofMapView();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ProofMapController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Proof map'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: controller.isLoading ? null : controller.load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _body(controller),
    );
  }

  Widget _body(ProofMapController controller) {
    if (controller.isLoading) return const LoadingView();
    if (controller.error != null) {
      return ErrorView(message: controller.error!, onRetry: controller.load);
    }
    if (controller.proofs.isEmpty) {
      return const EmptyView(
        message: 'No proofs yet. Each proof photo appears here at the place '
            'it was taken.',
        icon: Icons.map_outlined,
      );
    }
    return ProofMap(proofs: controller.proofs);
  }
}

/// The map itself, with a legend for the marker colours.
class ProofMap extends StatelessWidget {
  const ProofMap({super.key, required this.proofs});

  final List<ProjectProof> proofs;

  static double markerHue(ProofStatus status) => switch (status) {
        ProofStatus.approved => BitmapDescriptor.hueGreen,
        ProofStatus.pending => BitmapDescriptor.hueOrange,
        ProofStatus.rejected => BitmapDescriptor.hueRed,
      };

  /// The smallest box around every proof, or null for a single place.
  static LatLngBounds? boundsOf(List<ProjectProof> proofs) {
    final lats = proofs.map((p) => p.proof.latitude);
    final lngs = proofs.map((p) => p.proof.longitude);
    final south = lats.reduce(math.min), north = lats.reduce(math.max);
    final west = lngs.reduce(math.min), east = lngs.reduce(math.max);
    if (south == north && west == east) return null;
    return LatLngBounds(
      southwest: LatLng(south, west),
      northeast: LatLng(north, east),
    );
  }

  @override
  Widget build(BuildContext context) {
    final first = proofs.first.proof;
    final markers = {
      for (final item in proofs)
        Marker(
          markerId: MarkerId(item.proof.id),
          position: LatLng(item.proof.latitude, item.proof.longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(markerHue(item.proof.status)),
          infoWindow: InfoWindow(
            title: item.taskTitle,
            snippet: '${item.submitterName} · ${item.proof.status.label} · '
                '${DateFormatter.dateTime(item.proof.capturedAt)}',
          ),
        ),
    };

    return Stack(
      children: [
        GoogleMap(
          initialCameraPosition: CameraPosition(
            target: LatLng(first.latitude, first.longitude),
            zoom: 15,
          ),
          markers: markers,
          onMapCreated: (map) async {
            final bounds = boundsOf(proofs);
            if (bounds == null) return;
            try {
              await map.animateCamera(CameraUpdate.newLatLngBounds(bounds, 64));
            } catch (_) {
              // The map wasn't laid out yet; it stays on the first proof.
            }
          },
        ),
        // At the top, so it never covers the zoom buttons or the Google logo
        // at the bottom of the map.
        const Positioned(left: 12, right: 12, top: 12, child: _Legend()),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Card(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            'Green: approved · Orange: waiting · Red: rejected\n'
            'Tap a marker for details.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

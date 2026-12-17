import 'package:geolocator/geolocator.dart';

import '../../data/models/masjed_model.dart';
import '../../data/repositories/nearest_msajed_repo.dart';

abstract class NearestMasjedState {}

class NearestMasjedInitialState extends NearestMasjedState {}

class NearestMasjedLoadingState extends NearestMasjedState {}

class NearestMasjedSuccessState extends NearestMasjedState {
  final Position position;
  final List<MasjedModel> masjeds;
  final bool fromGeoapify;
  final Failure? searchFailure;

  NearestMasjedSuccessState({
    required this.position,
    required this.masjeds,
    this.fromGeoapify = false,
    this.searchFailure,
  });
}

class NearestMasjedErrorState extends NearestMasjedState {
  final Failure failure;

  NearestMasjedErrorState(this.failure);
}

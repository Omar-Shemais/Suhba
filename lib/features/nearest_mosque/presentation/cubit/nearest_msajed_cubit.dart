import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/repositories/nearest_msajed_repo.dart';
import 'nearest_msajed_states.dart';

class NearestMasjedCubit extends Cubit<NearestMasjedState> {
  NearestMasjedCubit(this.nearestMsajedRepo)
    : super(NearestMasjedInitialState());

  final NearestMsajedRepo nearestMsajedRepo;
  final _cancelToken = CancelToken();

  Future<void> getNearestMasjeds() async {
    if (isClosed || state is NearestMasjedLoadingState) return;
    emit(NearestMasjedLoadingState());

    final positionResult = await nearestMsajedRepo.getUserCurrentPosition();
    if (isClosed) return;

    await positionResult.fold(
      (failure) async => emit(NearestMasjedErrorState(failure)),
      (position) async {
        final result = await nearestMsajedRepo.getNearestMasjeds(
          position,
          cancelToken: _cancelToken,
        );
        if (isClosed) return;
        emit(
          result.fold(
            (failure) => NearestMasjedSuccessState(
              position: position,
              masjeds: const [],
              searchFailure: failure,
            ),
            (result) => NearestMasjedSuccessState(
              position: position,
              masjeds: result.mosques,
              fromGeoapify: result.fromGeoapify,
            ),
          ),
        );
      },
    );
  }

  @override
  Future<void> close() {
    _cancelToken.cancel();
    return super.close();
  }
}

import 'package:fpdart/fpdart.dart';

extension EitherX<L, R> on Either<L, R> {
  L? get leftOrNull => fold((L l) => l, (_) => null);
  R? get rightOrNull => fold((_) => null, (R r) => r);
}
import 'dart:io';

import '../../../core/config/server_config.dart';
import '../../../core/network/auth_http_executor.dart';
import '../../../core/strings/app_strings.dart';
import '../../online/data/auth_token_provider.dart';
import '../domain/objection/objection.dart';

sealed class ObjectionSubmitResult {
  const ObjectionSubmitResult();
}

class ObjectionSubmitSuccess extends ObjectionSubmitResult {
  final bool duplicate;
  const ObjectionSubmitSuccess({this.duplicate = false});
}

class ObjectionSubmitError extends ObjectionSubmitResult {
  final String message;
  final bool isDailyLimit;
  const ObjectionSubmitError(
    this.message, {
    this.isDailyLimit = false,
  });
}

abstract interface class ObjectionApiClient {
  Future<ObjectionSubmitResult> submitObjection({
    required String questionId,
    required String word,
    required ObjectionType type,
  });
}

class HttpObjectionApiClient implements ObjectionApiClient {
  final AuthTokenProvider authTokenProvider;
  final HttpClient Function()? clientFactory;
  final void Function()? onAccountDeleted;

  HttpObjectionApiClient({
    AuthTokenProvider? authTokenProvider,
    this.clientFactory,
    this.onAccountDeleted,
  }) : authTokenProvider =
            authTokenProvider ?? const FirebaseAuthTokenProvider();

  /// İstek gövdesi YALNIZCA `{ questionId, word, type }` içerir.
  /// matchId, roundIndex, attemptIndex, uid, zaman damgası GÖNDERİLMEZ.
  static Map<String, String> buildRequestBody({
    required String questionId,
    required String word,
    required ObjectionType type,
  }) {
    return <String, String>{
      'questionId': questionId.trim(),
      'word': word.trim(),
      'type': type.apiValue,
    };
  }

  @override
  Future<ObjectionSubmitResult> submitObjection({
    required String questionId,
    required String word,
    required ObjectionType type,
  }) async {
    final uri = Uri.parse(
      ServerConfig.joinUrl(ServerConfig.serverUrl, '/objections'),
    );

    try {
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: authTokenProvider,
        uri: uri,
        method: 'POST',
        clientFactory: clientFactory,
        jsonBody: buildRequestBody(
          questionId: questionId,
          word: word,
          type: type,
        ),
      );

      if (response == null) {
        return const ObjectionSubmitError(AppStrings.objectionNetworkError);
      }

      if (response.statusCode == 200) {
        bool duplicate = false;
        try {
          final decoded = response.decodeJsonMap();
          duplicate = decoded['duplicate'] == true;
        } catch (_) {}
        return ObjectionSubmitSuccess(duplicate: duplicate);
      } else if (response.statusCode == 429) {
        return const ObjectionSubmitError(
          AppStrings.objectionDailyLimitError,
          isDailyLimit: true,
        );
      } else if (response.statusCode == 410) {
        try {
          final decoded = response.decodeJsonMap();
          if (decoded['error'] == 'account_deleted') {
            onAccountDeleted?.call();
          }
        } catch (_) {}
        return const ObjectionSubmitError(AppStrings.objectionNetworkError);
      }

      return const ObjectionSubmitError(AppStrings.objectionNetworkError);
    } catch (_) {
      return const ObjectionSubmitError(AppStrings.objectionNetworkError);
    }
  }
}

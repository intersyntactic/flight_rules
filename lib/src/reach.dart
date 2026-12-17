import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show PostContent;
import 'package:is_file_request_vocabulary/is_file_request_vocabulary.dart'
    show FileText;
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart'
    show Args, ProgramName;
import 'package:is_relative_path_vocabulary/is_relative_path_vocabulary.dart'
    show RelativePath;
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show EntryId;
import 'package:is_sign_in_vocabulary/is_sign_in_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';

import 'read_strictly.dart';
import 'wire_helpers.dart';

/// A model call a loop proposes: the model-request entry, written on its
/// trajectory's chain before this, that holds exactly what is sent. What it
/// goes out as is the director's to grant.
final class ModelRequestEntryId {
  const ModelRequestEntryId({required this.request});

  /// [input] read back as [toJson] wrote it, refused under [field].
  static ModelRequestEntryId fromJson(Object? input, String field) {
    final json = objectAt(field, input);
    return atField(field, () {
      exactlyKeys(field, json, const {'request'});
      return ModelRequestEntryId(
        request:
            EntryId.parse(json.string('request')) ??
            (throw refused('$field.request', 'not an entry id')),
      );
    });
  }

  /// The model-request entry.
  final EntryId request;

  Object? toJson() => {'request': request.hex};
}

/// What an action would do to the world, typed, so the airlock can decide
/// and write it to the logbook without knowing the action's types: one per
/// [Program].
sealed class Reach {
  const Reach();
}

/// Reads the file at [path], as text or as its exact bytes. Either way it
/// reveals the same file, so a rule granting [path] grants both.
final class Reads extends Reach {
  const Reads(this.path, {this.as = ReadsAs.text});

  final RelativePath path;

  /// Which program reads it, so the logbook names the one that ran.
  final ReadsAs as;
}

/// How a [Reads] reads its file: [ReadFile] or [ReadFileBytes].
enum ReadsAs { text, bytes }

final class Writes extends Reach {
  const Writes(this.file);

  final FileText file;
}

/// Runs [program] with [args].
final class Runs extends Reach {
  const Runs(this.program, this.args);

  final ProgramName program;
  final Args args;
}

/// Reaches the world: makes [requests], exactly these, in order, each to its
/// origin as its sign-in.
///
/// Holds every exact request, bodies among them, so the decision is about
/// what will be sent: the airlock decides each request's origin, sign-in
/// and path together, never the origin alone, and grants each one a
/// redirect rule, all of them or none. Never empty and never a GET, since
/// it holds [ChangingRequests].
final class MakesWebRequests extends Reach {
  MakesWebRequests(this.changingRequests);

  final ChangingRequests changingRequests;

  List<ProposedRequest> get requests => changingRequests.requests;
}

/// Reaches the world with an address alone: a GET goes to [origin], as
/// [signIn] or under none when null, and its response's body is kept as
/// [fetch] asks. Its own reach, so a grant to post somewhere is not a grant
/// to fetch from it, or the other way round.
///
/// A null sign-in means no sign-in, never any: a rule granting a site under
/// no sign-in must not match a fetch that has one, or a grant to read a
/// page anonymously would let a trajectory read there as a bot. A rule
/// grants the origin and the sign-in together, never the origin alone.
final class FetchesFromWeb extends Reach {
  const FetchesFromWeb(this.fetch);

  final WebFetch fetch;

  Origin get origin => fetch.origin;
  SignIn? get signIn => fetch.signIn;
  WebPath get path => fetch.path;
}

/// Reaches the world: posts [content] to the conversation the trajectory
/// was started from, and only there. It names no conversation and no
/// sign-in, since the airlock grants the trajectory's own endpoint and the
/// sign-in to post as, so a grant to post is never a grant to post
/// anywhere else. Holds the exact text and footer, so the decision is
/// about what will be sent.
final class PostsToTrajectoryConversation extends Reach {
  const PostsToTrajectoryConversation(this.content);

  final PostContent content;
}

/// Reaches the model: [call] goes out with the texts its
/// [ModelRequestFromPieces] entry holds, as the [CallSettingsGranted] its
/// [Allow] carries.
final class CallsTheModel extends Reach {
  const CallsTheModel(this.call);

  final ModelRequestEntryId call;
}

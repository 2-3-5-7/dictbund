#ifndef RUNNER_REPLACE_COMMAND_H_
#define RUNNER_REPLACE_COMMAND_H_

// The last step of an update. The app unpacks its new version into
// <app>\.update\DictBund and starts that with `--replace <process id>`: it
// waits for the old version to end, moves its own files to <app> and opens
// the app from there. If that fails, the old files are put back.
//
// Returns false, having done nothing, when this is an ordinary start.
bool RunReplaceCommand();

#endif  // RUNNER_REPLACE_COMMAND_H_

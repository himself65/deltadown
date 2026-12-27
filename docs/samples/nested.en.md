A release plan you can follow line by line.

1. **Freeze the branch.** Merge what is ready and move the rest to the next milestone.
   - Close pull requests without a review
   - Ask the owners about the other ones
2. **Build it twice.** The two archives must be identical.

   ```sh
   npm ci && npm pack
   shasum -a 256 *.tgz
   ```

   If they differ, look for a timestamp or a random file name in the output.
3. **Try the archive in an empty project.** Not in your workspace, where a missing dependency still resolves.
4. **Tag, publish, then write the notes.**

> **Before you publish**
>
> - [x] The version number matches the tag
> - [x] The changelog names every breaking change
> - [ ] Somebody else has read both
>
> A version number can never be used twice. If something is wrong, publish the next one.

After an hour, install the package once more from the registry and run the example in the README.

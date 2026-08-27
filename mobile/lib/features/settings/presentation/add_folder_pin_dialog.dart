import 'package:flutter/material.dart';
import 'package:homesync_mobile/features/catalog/data/sync/folder_pin_models.dart';
import 'package:homesync_mobile/features/catalog/presentation/catalog_browse_tree.dart';
import 'package:path/path.dart' as p;

/// Dialog to create a path-prefix folder pin subscription.
class AddFolderPinDialog extends StatefulWidget {
  const AddFolderPinDialog({
    super.key,
    this.initialPrefix = '',
    this.initialName = '',
    this.initialLocalRoot = '',
    this.availablePrefixes = const [],
  });

  final String initialPrefix;
  final String initialName;
  final String initialLocalRoot;
  final List<String> availablePrefixes;

  @override
  State<AddFolderPinDialog> createState() => _AddFolderPinDialogState();
}

class _AddFolderPinDialogState extends State<AddFolderPinDialog> {
  late final TextEditingController _name;
  late final TextEditingController _localRoot;
  TextEditingController? _prefixField;
  String _prefixQuery = '';

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName);
    _localRoot = TextEditingController(text: widget.initialLocalRoot);
    _prefixQuery = widget.initialPrefix;
  }

  @override
  void dispose() {
    _name.dispose();
    _localRoot.dispose();
    super.dispose();
  }

  void _selectPrefix(String prefix) {
    final field = _prefixField;
    if (field != null) {
      field.text = prefix;
      field.selection = TextSelection.collapsed(offset: prefix.length);
    }
    setState(() => _prefixQuery = prefix);
    if (_name.text.trim().isEmpty) {
      _name.text = p.basename(prefix);
    }
  }

  List<String> get _matchingPrefixes => filterCatalogFolderPrefixes(
        widget.availablePrefixes,
        _prefixQuery,
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final suggestions = _matchingPrefixes;

    return AlertDialog(
      title: const Text('Keep folder on device'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'Obsidian vault',
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 8),
            Autocomplete<String>(
              initialValue: TextEditingValue(text: widget.initialPrefix),
              optionsBuilder: (value) {
                return filterCatalogFolderPrefixes(
                  widget.availablePrefixes,
                  value.text,
                );
              },
              onSelected: _selectPrefix,
              fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                _prefixField = controller;
                return TextField(
                  controller: controller,
                  focusNode: focusNode,
                  decoration: InputDecoration(
                    labelText: 'Catalog path prefix',
                    hintText: widget.availablePrefixes.isEmpty
                        ? 'vault'
                        : 'Type or pick a catalog folder',
                    helperText: 'Matches relative_path under this directory',
                    suffixIcon: widget.availablePrefixes.isEmpty
                        ? null
                        : Icon(
                            Icons.folder_outlined,
                            color: theme.colorScheme.primary,
                          ),
                  ),
                  textInputAction: TextInputAction.next,
                  onChanged: (value) => setState(() => _prefixQuery = value),
                  onSubmitted: (value) => onFieldSubmitted(),
                );
              },
              optionsViewBuilder: (context, onSelected, options) {
                return Align(
                  alignment: Alignment.topLeft,
                  child: Material(
                    elevation: 4,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxHeight: 200,
                        maxWidth: 320,
                      ),
                      child: ListView.builder(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        itemCount: options.length,
                        itemBuilder: (context, index) {
                          final option = options.elementAt(index);
                          return ListTile(
                            dense: true,
                            leading: const Icon(Icons.folder_outlined, size: 20),
                            title: Text(option),
                            onTap: () => onSelected(option),
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            ),
            if (widget.availablePrefixes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Catalog folders',
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: suggestions.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'No folders match “$_prefixQuery”.',
                          style: theme.textTheme.bodySmall,
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: suggestions.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final prefix = suggestions[index];
                          final selected =
                              normalizeFolderPinPrefix(_prefixQuery) == prefix;
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              selected
                                  ? Icons.folder_copy
                                  : Icons.folder_outlined,
                              size: 20,
                            ),
                            title: Text(prefix),
                            selected: selected,
                            onTap: () => _selectPrefix(prefix),
                          );
                        },
                      ),
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _localRoot,
              decoration: const InputDecoration(
                labelText: 'Phone folder',
                hintText: '/storage/emulated/0/Documents/Vault',
                helperText: 'Files are written here preserving subpaths',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final prefix =
                normalizeFolderPinPrefix(_prefixField?.text ?? _prefixQuery);
            final root = _localRoot.text.trim();
            if (prefix.isEmpty || root.isEmpty) return;
            Navigator.pop(
              context,
              (
                name: _name.text.trim().isEmpty ? prefix : _name.text.trim(),
                pathPrefix: prefix,
                localRoot: root,
              ),
            );
          },
          child: const Text('Keep on device'),
        ),
      ],
    );
  }
}

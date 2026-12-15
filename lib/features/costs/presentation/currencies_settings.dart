import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/date_format.dart';
import '../../../core/format/money_format.dart';
import '../../../core/widgets/external_link.dart';
import '../../../core/widgets/server_settings.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/daos/currency_dao.dart';
import '../../../l10n/app_localizations.dart';
import '../application/currency_providers.dart';
import '../data/exchange_rate_client.dart';
import '../domain/currency_catalog.dart';

/// Frankfurter's own site, credited where the rates are fetched.
const String kFrankfurterSiteUrl = 'https://frankfurter.dev/';

/// Settings block to manage the currencies an expense can be recorded in:
/// reorder them, add new ones, edit any of them (built-ins included), pick which
/// one is the **base**, and give the others their exchange rate against it.
///
/// The money counterpart to `TransportModesSettings`, with one difference that
/// runs through the whole screen: a currency in use cannot be deleted. A leg can
/// lose its transport mode and still be a leg, but an amount with no currency
/// means nothing — so the row says what still uses it instead.
///
/// The rates can also be fetched ([CurrencyController.fetchRates]), on a press
/// and at no other moment: the app asks a server only when the user does.
class CurrenciesSettings extends ConsumerStatefulWidget {
  const CurrenciesSettings({super.key});

  @override
  ConsumerState<CurrenciesSettings> createState() => _CurrenciesSettingsState();
}

class _CurrenciesSettingsState extends ConsumerState<CurrenciesSettings> {
  /// Whether rates are being fetched, which holds the button until they are.
  bool _fetching = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final currencies = ref.watch(currenciesProvider).value ?? const [];
    final counts = ref.watch(currencyCostCountsProvider).value ?? const {};
    final base = currencies.where((c) => c.isBase).firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            l10n.currencyBaseHelp,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (currencies.isEmpty)
          ListTile(
            title: Text(
              l10n.noCurrencies,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            // newIndex is already adjusted for the removal at oldIndex
            // (onReorderItem semantics), so it drops straight in.
            onReorderItem: (oldIndex, newIndex) {
              final ids = [for (final c in currencies) c.id];
              ids.insert(newIndex, ids.removeAt(oldIndex));
              ref.read(currencyControllerProvider).reorderCurrencies(ids);
            },
            children: [
              for (final (index, currency) in currencies.indexed)
                ListTile(
                  key: ValueKey(currency.id),
                  leading: IconButton(
                    icon: Icon(
                      currency.isBase ? Icons.star : Icons.star_border,
                      color: currency.isBase ? theme.colorScheme.primary : null,
                    ),
                    tooltip: currency.isBase
                        ? l10n.currencyBase
                        : l10n.currencyMakeBase,
                    onPressed: currency.isBase
                        ? null
                        : () => _makeBase(context, ref, currency),
                  ),
                  title: Text('${currency.symbol}  ${currency.code}'),
                  subtitle: Text(
                    _subtitle(l10n, currency, base, counts[currency.id] ?? 0),
                  ),
                  onTap: () => _editCurrency(context, ref, currency, base),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        color: theme.colorScheme.error,
                        tooltip: l10n.delete,
                        onPressed: () => _confirmDelete(context, ref, currency),
                      ),
                      ReorderableDragStartListener(
                        index: index,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(Icons.drag_handle),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                icon: const Icon(Icons.add),
                label: Text(l10n.currencyAdd),
                onPressed: () => _addCurrency(context, ref, base),
              ),
              TextButton.icon(
                icon: _fetching
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.currency_exchange),
                label: Text(l10n.currencyFetchRates),
                // Nothing to fetch without a base to fetch against, or without
                // another currency to fetch a rate for.
                onPressed: _fetching || base == null || currencies.length < 2
                    ? null
                    : _fetchRates,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: InkWell(
            onTap: () => openExternalLink(context, kFrankfurterSiteUrl),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                l10n.currencyFetchRatesSource,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        ),
        ServerSettings(
          provider: exchangeRateServerProvider,
          icon: Icons.dns_outlined,
          title: l10n.exchangeRateServer,
          hint: l10n.exchangeRateServerHint,
        ),
      ],
    );
  }

  /// Fetches the rates against the base and says what came of it: how many
  /// were updated, which currencies the server has none for, or why nothing
  /// could be fetched.
  Future<void> _fetchRates() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final base = (ref.read(currenciesProvider).value ?? const [])
        .where((c) => c.isBase)
        .firstOrNull;
    setState(() => _fetching = true);
    String? message;
    try {
      final result = await ref.read(currencyControllerProvider).fetchRates();
      if (result != null) {
        message = [
          if (result.updated.isNotEmpty)
            l10n.currencyFetchRatesDone(result.updated.length),
          if (result.missing.isNotEmpty)
            l10n.currencyFetchRatesMissing(result.missing.join(', ')),
        ].join(' ');
      }
    } on ExchangeRateException catch (error) {
      message = switch (error.failure) {
        ExchangeRateFailure.offline => l10n.currencyFetchRatesOffline,
        ExchangeRateFailure.unknownBase => l10n.currencyFetchRatesUnknownBase(
          base?.code ?? '',
        ),
        ExchangeRateFailure.server => l10n.currencyFetchRatesFailed,
      };
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
    if (message == null || message.isEmpty) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// The second line of a row: the base says so, another currency shows its rate
  /// against the base (or that it has none) and, for a fetched one, the day it
  /// was published, and either way how many expenses depend on it — which is
  /// what decides whether it can still be deleted.
  String _subtitle(
    AppLocalizations l10n,
    CurrencyRow currency,
    CurrencyRow? base,
    int costCount,
  ) {
    final usage = costCount == 0 ? null : l10n.currencyInUse(costCount);
    final rateDate = currency.rateDate;
    final rate = currency.isBase
        ? l10n.currencyBase
        : (currency.rate == null || base == null
              ? l10n.currencyRateNone
              : l10n.currencyRateExplains(
                  currency.code,
                  formatRate(currency.rate!),
                  base.code,
                ));
    return [
      rate,
      if (!currency.isBase && currency.rate != null && rateDate != null)
        l10n.currencyRateAsOf(formatFullDate(rateDate, l10n.localeName)),
      ?usage,
    ].join(' · ');
  }

  Future<void> _addCurrency(
    BuildContext context,
    WidgetRef ref,
    CurrencyRow? base,
  ) async {
    final existing = ref.read(currenciesProvider).value ?? const [];
    final result = await _showCurrencyDialog(
      context,
      title: AppLocalizations.of(context).currencyAddTitle,
      baseCode: base?.code,
      takenCodes: {for (final c in existing) c.code.toUpperCase()},
    );
    if (result == null) return;
    await ref
        .read(currencyControllerProvider)
        .addCurrency(
          code: result.code,
          symbol: result.symbol,
          rate: result.rate,
        );
  }

  Future<void> _editCurrency(
    BuildContext context,
    WidgetRef ref,
    CurrencyRow currency,
    CurrencyRow? base,
  ) async {
    final existing = ref.read(currenciesProvider).value ?? const [];
    final result = await _showCurrencyDialog(
      context,
      title: AppLocalizations.of(context).currencyEditTitle,
      baseCode: base?.code,
      // Its own code is not "taken" — only the others'.
      takenCodes: {
        for (final c in existing)
          if (c.id != currency.id) c.code.toUpperCase(),
      },
      initial: currency,
      // The base's rate is 1 by definition, so there is nothing to edit.
      showRate: !currency.isBase,
    );
    if (result == null) return;
    final controller = ref.read(currencyControllerProvider);
    await controller.editCurrency(
      currency.id,
      code: result.code,
      symbol: result.symbol,
    );
    // Only a rate that was edited: the field shows a stored one rounded, so
    // saving it unread would cut a fetched rate short and drop its date.
    if (!currency.isBase && result.rateChanged) {
      await controller.setRate(currency.id, result.rate);
    }
  }

  /// Moves the base. Warns first when the target has no rate of its own, since
  /// the other rates then have nothing to be re-expressed against and are lost.
  Future<void> _makeBase(
    BuildContext context,
    WidgetRef ref,
    CurrencyRow currency,
  ) async {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(currencyControllerProvider);
    if (await controller.rebaseClearsRates(currency.id)) {
      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.currencyRebaseWarnTitle),
          content: Text(l10n.currencyRebaseWarnBody(currency.code)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.currencyMakeBase),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await controller.setBase(currency.id);
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    CurrencyRow currency,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // Refuse up front rather than opening a confirmation the delete would then
    // reject: the reason is the answer, not the question.
    if (currency.isBase) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.currencyDeleteBlockedBase)));
      return;
    }
    final inUse =
        (ref.read(currencyCostCountsProvider).value ?? const {})[currency.id] ??
        0;
    if (inUse > 0) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              l10n.currencyDeleteBlockedInUse(currency.code, inUse),
            ),
          ),
        );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.currencyDeleteConfirmTitle),
        content: Text(l10n.currencyDeleteConfirmBody(currency.code)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(currencyControllerProvider).deleteCurrency(currency.id);
    } on CurrencyInUseException catch (error) {
      // The counts stream could have moved on between the check and the tap.
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error.isBase
                  ? l10n.currencyDeleteBlockedBase
                  : l10n.currencyDeleteBlockedInUse(
                      currency.code,
                      error.costCount,
                    ),
            ),
          ),
        );
    }
  }
}

/// What the add/edit dialog hands back. [rateChanged] says whether the rate
/// field was edited at all.
typedef _CurrencyEdit = ({
  String code,
  String symbol,
  double? rate,
  bool rateChanged,
});

/// The add/edit form: code, symbol and — for anything but the base — the rate
/// against the base. Three fields in one dialog rather than three prompts,
/// because a currency is not useful until all three are settled.
Future<_CurrencyEdit?> _showCurrencyDialog(
  BuildContext context, {
  required String title,
  required String? baseCode,
  required Set<String> takenCodes,
  CurrencyRow? initial,
  bool showRate = true,
}) {
  return showDialog<_CurrencyEdit>(
    context: context,
    builder: (context) => _CurrencyDialog(
      title: title,
      baseCode: baseCode,
      takenCodes: takenCodes,
      initial: initial,
      showRate: showRate,
    ),
  );
}

class _CurrencyDialog extends StatefulWidget {
  const _CurrencyDialog({
    required this.title,
    required this.baseCode,
    required this.takenCodes,
    required this.initial,
    required this.showRate,
  });

  final String title;
  final String? baseCode;
  final Set<String> takenCodes;
  final CurrencyRow? initial;
  final bool showRate;

  @override
  State<_CurrencyDialog> createState() => _CurrencyDialogState();
}

class _CurrencyDialogState extends State<_CurrencyDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _codeController = TextEditingController(
    text: widget.initial?.code ?? '',
  );
  late final _symbolController = TextEditingController(
    text: widget.initial?.symbol ?? '',
  );
  final _codeFocus = FocusNode();

  /// The symbol last filled in from the catalog, so picking another entry
  /// replaces it while a symbol the user typed is kept.
  String? _catalogSymbol;

  /// The rate as the field first shows it, to tell an edit from none.
  late final String _initialRateText = widget.initial?.rate == null
      ? ''
      : formatRate(widget.initial!.rate!);
  late final _rateController = TextEditingController(text: _initialRateText);

  @override
  void dispose() {
    _codeController.dispose();
    _symbolController.dispose();
    _codeFocus.dispose();
    _rateController.dispose();
    super.dispose();
  }

  /// Under the code: the currency's name and that its rate can be fetched, or
  /// that it cannot. Nothing while the field is empty.
  String? _codeHelp(AppLocalizations l10n) {
    final code = _codeController.text.trim();
    if (code.isEmpty) return null;
    final known = catalogCurrency(code);
    return known == null
        ? l10n.currencyCatalogNoMatch
        : l10n.currencyCatalogMatch(known.nameIn(l10n.localeName));
  }

  /// Takes an entry picked from the catalog, and its symbol unless the user
  /// typed one of their own.
  void _pickFromCatalog(CatalogCurrency currency) {
    final symbol = _symbolController.text.trim();
    if (symbol.isEmpty || symbol == _catalogSymbol) {
      _symbolController.text = currency.symbol;
      _catalogSymbol = currency.symbol;
    }
    setState(() {});
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final code = _codeController.text.trim().toUpperCase();
    final symbol = _symbolController.text.trim();
    Navigator.pop(context, (
      code: code,
      // A currency with no symbol of its own simply shows its code — plenty
      // have no glyph, and a blank prefix would leave the amount unlabelled.
      symbol: symbol.isEmpty ? code : symbol,
      rate: widget.showRate ? parseRate(_rateController.text) : null,
      rateChanged:
          widget.showRate &&
          _rateController.text.trim() != _initialRateText.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final baseCode = widget.baseCode;
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Typing filters the catalog by code or name; a code that is in
            // none is still taken as typed.
            RawAutocomplete<CatalogCurrency>(
              textEditingController: _codeController,
              focusNode: _codeFocus,
              displayStringForOption: (c) => c.code,
              optionsBuilder: (value) => searchCatalog(
                value.text,
                l10n.localeName,
                exclude: widget.takenCodes,
              ),
              onSelected: _pickFromCatalog,
              fieldViewBuilder: (context, controller, focusNode, onSubmit) =>
                  TextFormField(
                    controller: controller,
                    focusNode: focusNode,
                    autofocus: widget.initial == null,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [LengthLimitingTextInputFormatter(8)],
                    decoration: InputDecoration(
                      labelText: l10n.currencyCode,
                      hintText: l10n.currencyCodeSearchHint,
                      helperText: _codeHelp(l10n),
                      helperMaxLines: 2,
                    ),
                    // The rate field's helper names this code ("what one JPY is
                    // worth in EUR"), and the helper above says whether its rate
                    // can be fetched, so both follow what is being typed.
                    onChanged: (_) => setState(() {}),
                    onFieldSubmitted: (_) => onSubmit(),
                    validator: (value) {
                      final code = (value ?? '').trim().toUpperCase();
                      if (code.isEmpty) return l10n.currencyCodeRequired;
                      if (widget.takenCodes.contains(code)) {
                        return l10n.currencyCodeTaken;
                      }
                      return null;
                    },
                  ),
              optionsViewBuilder: (context, onSelected, options) =>
                  _CatalogOptions(
                    options: options,
                    onSelected: onSelected,
                    localeName: l10n.localeName,
                  ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _symbolController,
              inputFormatters: [LengthLimitingTextInputFormatter(8)],
              decoration: InputDecoration(
                labelText: l10n.currencySymbol,
                hintText: l10n.currencySymbolHint,
              ),
            ),
            if (widget.showRate && baseCode != null) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _rateController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: InputDecoration(
                  labelText: l10n.currencyRate,
                  helperText: l10n.currencyRateHelp(
                    _codeController.text.trim().isEmpty
                        ? l10n.currencyCode
                        : _codeController.text.trim().toUpperCase(),
                    baseCode,
                  ),
                  helperMaxLines: 3,
                ),
                // Empty is allowed and means "no rate": the app then declines
                // to convert rather than inventing a number.
                validator: (value) {
                  final text = (value ?? '').trim();
                  if (text.isEmpty) return null;
                  return parseRate(text) == null
                      ? l10n.currencyRateInvalid
                      : null;
                },
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.save)),
      ],
    );
  }
}

/// The catalog entries matching the code field, below it: code, name and
/// symbol, tap to take one.
class _CatalogOptions extends StatelessWidget {
  const _CatalogOptions({
    required this.options,
    required this.onSelected,
    required this.localeName,
  });

  final Iterable<CatalogCurrency> options;
  final AutocompleteOnSelected<CatalogCurrency> onSelected;
  final String localeName;

  @override
  Widget build(BuildContext context) {
    final list = options.toList();
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 240),
          child: ListView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            itemCount: list.length,
            itemBuilder: (context, index) {
              final currency = list[index];
              return ListTile(
                dense: true,
                title: Text(currency.code),
                subtitle: Text(currency.nameIn(localeName)),
                trailing: Text(currency.symbol),
                onTap: () => onSelected(currency),
              );
            },
          ),
        ),
      ),
    );
  }
}

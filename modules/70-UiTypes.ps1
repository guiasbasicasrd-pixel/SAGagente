# ============================================================================
# ElvisLab - Controles WinForms personalizados y modelos de UI
# ============================================================================

function Initialize-UiTypes {
    if ('ElvisCardsView' -as [type]) { return }

    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing

    $code = @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class ElvisProgram
{
    public string Id;
    public string Name;
    public string Category;
    public string BadgeText;
    public Color BadgeColor = Color.FromArgb(88, 101, 242);
    public Image Icon;
    public bool Selected;
    public bool Installed;
    public string Status;
    public int StatusKind;
}

public class ElvisCardsView : ScrollableControl
{
    private List<ElvisProgram> programs = new List<ElvisProgram>();
    private Dictionary<string, Rectangle> cardRects = new Dictionary<string, Rectangle>();
    private Dictionary<string, Rectangle> headerRects = new Dictionary<string, Rectangle>();
    private HashSet<string> collapsed = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    private bool layoutDirty = true;
    private string hoverCard = null;
    private string hoverHeader = null;
    private string filterText = "";
    private bool installedOnly = false;
    private string categoryFilter = "";
    private List<string> cardOrder = new List<string>();
    private int focusIndex = -1;
    private Font titleFont;
    private Font detailFont;
    private Font headerFont;
    private Font badgeFont;
    private float layoutScale = 1f;

    public event EventHandler SelectionChanged;

    public ElvisCardsView()
    {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.Selectable, true);
        BackColor = Color.FromArgb(30, 31, 34);
        AutoScroll = true;
        TabStop = true;
        // RU-03: el control se anuncia como lista y recibe foco por teclado.
        AccessibleRole = AccessibleRole.List;
        AccessibleName = "Lista de programas";
        AccessibleDescription = "Usa las flechas para moverte, Espacio para marcar y Enter para marcar o desmarcar.";
        titleFont = new Font("Segoe UI", 11f, FontStyle.Regular);
        detailFont = new Font("Segoe UI", 9.5f, FontStyle.Regular);
        headerFont = new Font("Segoe UI", 11.5f, FontStyle.Bold);
        badgeFont = new Font("Segoe UI", 9.5f, FontStyle.Bold);
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            if (titleFont != null) { titleFont.Dispose(); }
            if (detailFont != null) { detailFont.Dispose(); }
            if (headerFont != null) { headerFont.Dispose(); }
            if (badgeFont != null) { badgeFont.Dispose(); }
        }
        base.Dispose(disposing);
    }

    public int SelectedCount
    {
        get
        {
            int count = 0;
            for (int i = 0; i < programs.Count; i++)
            {
                if (programs[i].Selected) { count++; }
            }
            return count;
        }
    }

    public void SetPrograms(List<ElvisProgram> items)
    {
        programs = items == null ? new List<ElvisProgram>() : items;
        layoutDirty = true;
        Invalidate();
    }

    public void SetFilter(string text)
    {
        filterText = text == null ? "" : text.Trim();
        layoutDirty = true;
        Invalidate();
    }

    public void SetInstalledOnly(bool value)
    {
        installedOnly = value;
        layoutDirty = true;
        Invalidate();
    }

    public void SetCategory(string value)
    {
        categoryFilter = value == null ? "" : value.Trim();
        layoutDirty = true;
        Invalidate();
    }

    public string[] GetSelectedIds()
    {
        return programs.Where(p => p.Selected).Select(p => p.Id).ToArray();
    }

    public void SelectAll()
    {
        for (int i = 0; i < programs.Count; i++) { programs[i].Selected = true; }
        Invalidate();
        RaiseSelectionChanged();
    }

    public void ClearSelection()
    {
        for (int i = 0; i < programs.Count; i++) { programs[i].Selected = false; }
        Invalidate();
        RaiseSelectionChanged();
    }

    public void ExpandAll()
    {
        collapsed.Clear();
        layoutDirty = true;
        Invalidate();
    }

    public void CollapseAll()
    {
        collapsed.Clear();
        foreach (var group in programs.GroupBy(p => CategoryOf(p))) { collapsed.Add(group.Key); }
        layoutDirty = true;
        Invalidate();
    }

    public void SetStatus(string id, string status, int kind)
    {
        ElvisProgram target = programs.FirstOrDefault(p => string.Equals(p.Id, id, StringComparison.OrdinalIgnoreCase));
        if (target == null) { return; }
        target.Status = status;
        target.StatusKind = kind;
        Invalidate();
    }

    private void RaiseSelectionChanged()
    {
        if (SelectionChanged != null) { SelectionChanged(this, EventArgs.Empty); }
    }

    private static string CategoryOf(ElvisProgram p)
    {
        return string.IsNullOrEmpty(p.Category) ? "Programas" : p.Category;
    }

    private bool Matches(ElvisProgram p)
    {
        if (installedOnly && !p.Installed) { return false; }
        if (!string.IsNullOrEmpty(categoryFilter) && !string.Equals(p.Category, categoryFilter, StringComparison.OrdinalIgnoreCase)) { return false; }
        if (string.IsNullOrEmpty(filterText)) { return true; }
        string needle = filterText.ToLowerInvariant();
        if (p.Name != null && p.Name.ToLowerInvariant().Contains(needle)) { return true; }
        if (p.Category != null && p.Category.ToLowerInvariant().Contains(needle)) { return true; }
        return false;
    }

    protected override void OnResize(EventArgs e)
    {
        base.OnResize(e);
        layoutDirty = true;
        Invalidate();
    }

    private void EnsureLayout()
    {
        if (!layoutDirty) { return; }
        layoutDirty = false;
        cardRects.Clear();
        headerRects.Clear();
        cardOrder.Clear();

        float scale = 1f;
        try { using (Graphics graphics = CreateGraphics()) { scale = graphics.DpiX / 96f; } } catch { }
        if (scale <= 0f || float.IsNaN(scale)) { scale = 1f; }
        layoutScale = scale;

        int pad = (int)Math.Round(18 * scale);
        // Tarjetas mas anchas y con espacio para dos lineas de titulo: los
        // nombres largos (por ejemplo drivers de impresora) ya no se cortan.
        int cardW = (int)Math.Round(306 * scale);
        int cardH = (int)Math.Round(72 * scale);
        int gap = (int)Math.Round(10 * scale);
        int headerH = (int)Math.Round(34 * scale);
        int headerRectH = (int)Math.Round(28 * scale);
        int sectionGap = (int)Math.Round(14 * scale);

        int available = ClientSize.Width - (pad * 2);
        int columns = Math.Max(1, (available + gap) / (cardW + gap));
        int y = pad;

        foreach (var group in programs.Where(p => Matches(p)).GroupBy(p => CategoryOf(p)))
        {
            headerRects[group.Key] = new Rectangle(pad, y, available, headerRectH);
            y += headerH;

            if (!collapsed.Contains(group.Key))
            {
                int col = 0;
                foreach (var p in group)
                {
                    int x = pad + (col * (cardW + gap));
                    cardRects[p.Id] = new Rectangle(x, y, cardW, cardH);
                    cardOrder.Add(p.Id);
                    col++;
                    if (col >= columns)
                    {
                        col = 0;
                        y += cardH + gap;
                    }
                }
                if (col != 0) { y += cardH + gap; }
            }
            y += sectionGap;
        }

        Size desired = new Size(0, y + pad);
        if (AutoScrollMinSize != desired) { AutoScrollMinSize = desired; }
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        EnsureLayout();
        Graphics g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
        g.Clear(BackColor);

        int scroll = AutoScrollPosition.Y;

        foreach (var entry in headerRects)
        {
            Rectangle rect = entry.Value;
            rect.Offset(0, scroll);
            DrawHeader(g, entry.Key, rect);
        }

        foreach (var entry in cardRects)
        {
            ElvisProgram program = programs.FirstOrDefault(p => p.Id == entry.Key);
            if (program == null) { continue; }
            Rectangle rect = entry.Value;
            rect.Offset(0, scroll);
            DrawCard(g, program, rect);
        }

        // RU-02: foco visible sobre la tarjeta seleccionada con el teclado.
        if (Focused && focusIndex >= 0 && focusIndex < cardOrder.Count)
        {
            Rectangle focusRect;
            if (cardRects.TryGetValue(cardOrder[focusIndex], out focusRect))
            {
                focusRect.Offset(0, scroll);
                using (Pen pen = new Pen(Color.FromArgb(130, 185, 255), 2f))
                {
                    pen.DashStyle = System.Drawing.Drawing2D.DashStyle.Dot;
                    g.DrawRectangle(pen, focusRect.X + 1, focusRect.Y + 1, focusRect.Width - 3, focusRect.Height - 3);
                }
            }
        }

        // RU-09: estado vacio claro cuando el filtro no deja nada.
        if (cardOrder.Count == 0)
        {
            string emptyText = "No hay programas que coincidan";
            string emptyHint = "Cambia la busqueda o quita los filtros.";
            SizeF size = g.MeasureString(emptyText, titleFont);
            SizeF hintSize = g.MeasureString(emptyHint, detailFont);
            float x = Math.Max(16f, (ClientSize.Width - size.Width) / 2f);
            float y = Math.Max(24f, (ClientSize.Height - (size.Height + hintSize.Height + 8)) / 2f);
            using (SolidBrush brush = new SolidBrush(Color.FromArgb(210, 214, 219)))
            {
                g.DrawString(emptyText, titleFont, brush, x, y);
            }
            using (SolidBrush brush = new SolidBrush(Color.FromArgb(154, 160, 166)))
            {
                g.DrawString(emptyHint, detailFont, brush, Math.Max(16f, (ClientSize.Width - hintSize.Width) / 2f), y + size.Height + 8);
            }
        }
    }

    private void DrawHeader(Graphics g, string text, Rectangle rect)
    {
        bool isCollapsed = collapsed.Contains(text);
        Color accent = Color.FromArgb(90, 169, 230);
        float scale = rect.Height / 28f;

        using (SolidBrush brush = new SolidBrush(accent))
        {
            g.DrawString(text, headerFont, brush, (float)rect.X, (float)(rect.Y + (2 * scale)));
        }

        SizeF size = g.MeasureString(text, headerFont);
        int lineX = rect.X + (int)Math.Round(size.Width) + (int)Math.Round(10 * scale);
        using (Pen pen = new Pen(Color.FromArgb(58, 60, 65)))
        {
            int lineY = rect.Y + (int)Math.Round(14 * scale);
            g.DrawLine(pen, lineX, lineY, rect.Right - (int)Math.Round(24 * scale), lineY);
        }

        using (Pen pen = new Pen(Color.FromArgb(140, 143, 148), 1.6f * scale))
        {
            PointF[] points;
            if (isCollapsed)
            {
                points = new PointF[]
                {
                    new PointF(rect.Right - (17 * scale), rect.Y + (7 * scale)),
                    new PointF(rect.Right - (11 * scale), rect.Y + (13 * scale)),
                    new PointF(rect.Right - (17 * scale), rect.Y + (19 * scale))
                };
            }
            else
            {
                points = new PointF[]
                {
                    new PointF(rect.Right - (20 * scale), rect.Y + (9 * scale)),
                    new PointF(rect.Right - (13 * scale), rect.Y + (16 * scale)),
                    new PointF(rect.Right - (6 * scale), rect.Y + (9 * scale))
                };
            }
            g.DrawLines(pen, points);
        }
    }

    private void DrawCard(Graphics g, ElvisProgram program, Rectangle rect)
    {
        bool hover = string.Equals(hoverCard, program.Id, StringComparison.OrdinalIgnoreCase);
        float scale = layoutScale;
        if (scale <= 0f || float.IsNaN(scale)) { scale = 1f; }

        Color background = hover ? Color.FromArgb(53, 55, 60) : Color.FromArgb(43, 45, 49);
        Color border = program.Selected
            ? Color.FromArgb(59, 165, 93)
            : (hover ? Color.FromArgb(74, 76, 82) : Color.FromArgb(58, 59, 64));

        using (GraphicsPath path = RoundedRect(rect, (int)Math.Round(6 * scale)))
        {
            using (SolidBrush brush = new SolidBrush(background))
            {
                g.FillPath(brush, path);
            }
            using (Pen pen = new Pen(border, (program.Selected ? 1.6f : 1f) * scale))
            {
                g.DrawPath(pen, path);
            }
        }

        int badgeSize = (int)Math.Round(30 * scale);
        int badgeX = rect.X + (int)Math.Round(8 * scale);
        Rectangle badge = new Rectangle(badgeX, rect.Y + ((rect.Height - badgeSize) / 2), badgeSize, badgeSize);
        if (program.Icon != null)
        {
            g.DrawImage(program.Icon, badge);
        }
        else
        {
            using (GraphicsPath path = RoundedRect(badge, (int)Math.Round(5 * scale)))
            {
                using (SolidBrush brush = new SolidBrush(program.BadgeColor))
                {
                    g.FillPath(brush, path);
                }
            }
            string badgeText = string.IsNullOrEmpty(program.BadgeText) ? "?" : program.BadgeText;
            using (SolidBrush brush = new SolidBrush(Color.White))
            using (StringFormat format = new StringFormat())
            {
                format.Alignment = StringAlignment.Center;
                format.LineAlignment = StringAlignment.Center;
                g.DrawString(badgeText, badgeFont, brush, badge, format);
            }
        }

        int textX = rect.X + (int)Math.Round(46 * scale);
        int textRight = rect.Right - (int)Math.Round(28 * scale);

        Rectangle titleRect = new Rectangle(
            textX,
            rect.Y + (int)Math.Round(4 * scale),
            textRight - textX,
            (int)Math.Round(40 * scale));
        TextRenderer.DrawText(
            g,
            program.Name,
            titleFont,
            titleRect,
            Color.FromArgb(227, 229, 232),
            TextFormatFlags.Left | TextFormatFlags.Top | TextFormatFlags.WordBreak | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPadding);

        string status = program.Status;
        if (string.IsNullOrEmpty(status)) { status = program.Installed ? "Instalado" : "No instalado"; }

        Color statusColor = Color.FromArgb(154, 160, 166);
        // RU-04: colores de estado con contraste >= 4.5:1 sobre la tarjeta.
        if (program.StatusKind == 1) { statusColor = Color.FromArgb(86, 196, 124); }
        else if (program.StatusKind == 2) { statusColor = Color.FromArgb(255, 140, 140); }
        else if (program.StatusKind == 3) { statusColor = Color.FromArgb(230, 160, 40); }
        else if (program.Installed) { statusColor = Color.FromArgb(86, 196, 124); }

        Rectangle detailRect = new Rectangle(
            textX,
            rect.Y + (int)Math.Round(47 * scale),
            textRight - textX,
            (int)Math.Round(18 * scale));
        TextRenderer.DrawText(
            g,
            status,
            detailFont,
            detailRect,
            statusColor,
            TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPadding);

        int cx = rect.Right - (int)Math.Round(15 * scale);
        int cy = rect.Y + (rect.Height / 2);
        int radius = (int)Math.Round(9 * scale);

        if (program.Selected)
        {
            using (SolidBrush brush = new SolidBrush(Color.FromArgb(59, 165, 93)))
            {
                g.FillEllipse(brush, cx - radius, cy - radius, radius * 2, radius * 2);
            }
            using (Pen pen = new Pen(Color.White, 1.8f * scale))
            {
                pen.StartCap = LineCap.Round;
                pen.EndCap = LineCap.Round;
                g.DrawLines(pen, new PointF[]
                {
                    new PointF(cx - (4 * scale), cy),
                    new PointF(cx - (1 * scale), cy + (3 * scale)),
                    new PointF(cx + (4 * scale), cy - (3 * scale))
                });
            }
        }
        else
        {
            Color ring = hover ? Color.FromArgb(120, 124, 130) : Color.FromArgb(92, 95, 102);
            using (Pen pen = new Pen(ring, 1.4f * scale))
            {
                g.DrawEllipse(pen, cx - radius, cy - radius, radius * 2, radius * 2);
            }
        }
    }

    private static GraphicsPath RoundedRect(Rectangle rect, int radius)
    {
        GraphicsPath path = new GraphicsPath();
        int d = radius * 2;
        path.AddArc(rect.X, rect.Y, d, d, 180, 90);
        path.AddArc(rect.Right - d, rect.Y, d, d, 270, 90);
        path.AddArc(rect.Right - d, rect.Bottom - d, d, d, 0, 90);
        path.AddArc(rect.X, rect.Bottom - d, d, d, 90, 90);
        path.CloseFigure();
        return path;
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        base.OnMouseMove(e);
        EnsureLayout();

        Point content = new Point(e.X - AutoScrollPosition.X, e.Y - AutoScrollPosition.Y);
        string newCard = null;
        string newHeader = null;

        foreach (var entry in cardRects)
        {
            if (entry.Value.Contains(content)) { newCard = entry.Key; break; }
        }
        if (newCard == null)
        {
            foreach (var entry in headerRects)
            {
                if (entry.Value.Contains(content)) { newHeader = entry.Key; break; }
            }
        }

        if (newCard != hoverCard || newHeader != hoverHeader)
        {
            hoverCard = newCard;
            hoverHeader = newHeader;
            Cursor = (newCard != null || newHeader != null) ? Cursors.Hand : Cursors.Default;
            Invalidate();
        }
    }

    protected override void OnMouseLeave(EventArgs e)
    {
        base.OnMouseLeave(e);
        if (hoverCard != null || hoverHeader != null)
        {
            hoverCard = null;
            hoverHeader = null;
            Cursor = Cursors.Default;
            Invalidate();
        }
    }

    protected override void OnMouseClick(MouseEventArgs e)
    {
        base.OnMouseClick(e);
        EnsureLayout();

        Point content = new Point(e.X - AutoScrollPosition.X, e.Y - AutoScrollPosition.Y);

        foreach (var entry in cardRects)
        {
            if (entry.Value.Contains(content))
            {
                ElvisProgram program = programs.FirstOrDefault(p => p.Id == entry.Key);
                if (program != null)
                {
                    program.Selected = !program.Selected;
                    Invalidate();
                    RaiseSelectionChanged();
                }
                return;
            }
        }

        foreach (var entry in headerRects)
        {
            if (entry.Value.Contains(content))
            {
                if (collapsed.Contains(entry.Key)) { collapsed.Remove(entry.Key); }
                else { collapsed.Add(entry.Key); }
                layoutDirty = true;
                Invalidate();
                return;
            }
        }
    }

    // RU-01: navegacion por teclado dentro de la lista de tarjetas.
    protected override bool IsInputKey(Keys keyData)
    {
        switch (keyData & Keys.KeyCode)
        {
            case Keys.Left:
            case Keys.Right:
            case Keys.Up:
            case Keys.Down:
            case Keys.Space:
            case Keys.Enter:
            case Keys.Home:
            case Keys.End:
                return true;
        }
        return base.IsInputKey(keyData);
    }

    protected override void OnKeyDown(KeyEventArgs e)
    {
        base.OnKeyDown(e);
        EnsureLayout();
        if (cardOrder.Count == 0) { return; }

        if (focusIndex < 0) { focusIndex = 0; }

        int previous = focusIndex;
        switch (e.KeyCode)
        {
            case Keys.Left: focusIndex = Math.Max(0, focusIndex - 1); break;
            case Keys.Up: focusIndex = Math.Max(0, focusIndex - 4); break;
            case Keys.Right: focusIndex = Math.Min(cardOrder.Count - 1, focusIndex + 1); break;
            case Keys.Down: focusIndex = Math.Min(cardOrder.Count - 1, focusIndex + 4); break;
            case Keys.Home: focusIndex = 0; break;
            case Keys.End: focusIndex = cardOrder.Count - 1; break;
            case Keys.Space:
            case Keys.Enter:
                ElvisProgram focused = programs.FirstOrDefault(p => p.Id == cardOrder[focusIndex]);
                if (focused != null)
                {
                    focused.Selected = !focused.Selected;
                    Invalidate();
                    RaiseSelectionChanged();
                }
                e.Handled = true;
                return;
            default:
                return;
        }

        if (previous != focusIndex)
        {
            ScrollToCard(cardOrder[focusIndex]);
            Invalidate();
        }
        e.Handled = true;
    }

    private void ScrollToCard(string id)
    {
        Rectangle rect;
        if (!cardRects.TryGetValue(id, out rect)) { return; }
        int top = rect.Y + AutoScrollPosition.Y;
        int bottom = top + rect.Height;
        if (top < 0) { AutoScrollPosition = new Point(-AutoScrollPosition.X, Math.Max(0, rect.Y - 8)); }
        else if (bottom > ClientSize.Height) { AutoScrollPosition = new Point(-AutoScrollPosition.X, rect.Y - ClientSize.Height + rect.Height + 8); }
    }

    protected override void OnGotFocus(EventArgs e)
    {
        base.OnGotFocus(e);
        if (focusIndex < 0 && cardOrder.Count > 0) { focusIndex = 0; }
        Invalidate();
    }

    protected override void OnLostFocus(EventArgs e)
    {
        base.OnLostFocus(e);
        Invalidate();
    }
}

public class ElvisToggle : Control
{
    private bool isChecked;
    public event EventHandler CheckedChanged;

    public ElvisToggle()
    {
        SetStyle(
            ControlStyles.UserPaint |
            ControlStyles.AllPaintingInWmPaint |
            ControlStyles.OptimizedDoubleBuffer |
            ControlStyles.ResizeRedraw |
            ControlStyles.Selectable,
            true);
        BackColor = Color.FromArgb(43, 45, 49);
        ForeColor = Color.FromArgb(227, 229, 232);
        Cursor = Cursors.Hand;
        Size = new Size(200, 24);
        // RU-03: se anuncia como casilla y expone su estado.
        AccessibleRole = AccessibleRole.CheckButton;
        TabStop = true;
    }

    public string AccessibleText
    {
        get { return Text; }
        set { Text = value; }
    }

    public bool Checked
    {
        get { return isChecked; }
        set
        {
            if (isChecked == value) { return; }
            isChecked = value;
            Invalidate();
            if (CheckedChanged != null) { CheckedChanged(this, EventArgs.Empty); }
        }
    }

    protected override void OnTextChanged(EventArgs e)
    {
        base.OnTextChanged(e);
        // El nombre accesible sigue al texto visible.
        AccessibleName = Text;
        Invalidate();
    }

    protected override void OnEnabledChanged(EventArgs e)
    {
        base.OnEnabledChanged(e);
        Invalidate();
    }

    protected override void OnGotFocus(EventArgs e)
    {
        base.OnGotFocus(e);
        Invalidate();
    }

    protected override void OnLostFocus(EventArgs e)
    {
        base.OnLostFocus(e);
        Invalidate();
    }

    protected override bool IsInputKey(Keys keyData)
    {
        if (keyData == Keys.Space || keyData == Keys.Enter) { return true; }
        return base.IsInputKey(keyData);
    }

    protected override void OnKeyDown(KeyEventArgs e)
    {
        if (Enabled && (e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter))
        {
            Checked = !Checked;
            e.Handled = true;
        }
        base.OnKeyDown(e);
    }

    protected override void OnMouseClick(MouseEventArgs e)
    {
        base.OnMouseClick(e);
        if (!Enabled) { return; }
        Checked = !Checked;
        Focus();
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(BackColor);

        float scale = g.DpiX / 96f;
        if (scale <= 0f || float.IsNaN(scale)) { scale = 1f; }

        int trackWidth = (int)Math.Round(36 * scale);
        int trackHeight = (int)Math.Round(18 * scale);
        int trackX = (int)Math.Round(2 * scale);
        int trackY = (Height - trackHeight) / 2;
        int knobSize = (int)Math.Round(14 * scale);
        int knobOffset = (int)Math.Round(2 * scale);
        int textGap = (int)Math.Round(10 * scale);

        Color trackColor;
        if (!Enabled) { trackColor = Color.FromArgb(62, 64, 70); }
        else if (isChecked) { trackColor = Color.FromArgb(47, 111, 208); }
        else { trackColor = Color.FromArgb(86, 90, 98); }

        Rectangle track = new Rectangle(trackX, trackY, trackWidth, trackHeight);
        using (GraphicsPath path = RoundedRect(track, trackHeight / 2))
        using (SolidBrush brush = new SolidBrush(trackColor))
        {
            g.FillPath(brush, path);
        }

        int knobX = isChecked ? trackX + trackWidth - knobSize - knobOffset : trackX + knobOffset;
        int knobY = trackY + (trackHeight - knobSize) / 2;
        using (SolidBrush brush = new SolidBrush(Enabled ? Color.White : Color.FromArgb(175, 178, 184)))
        {
            g.FillEllipse(brush, knobX, knobY, knobSize, knobSize);
        }

        Color textColor = Enabled ? ForeColor : Color.FromArgb(125, 128, 134);
        int textX = trackX + trackWidth + textGap;
        Rectangle textRect = new Rectangle(textX, 0, Width - textX, Height);
        TextRenderer.DrawText(
            g,
            Text,
            Font,
            textRect,
            textColor,
            TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPadding);

        if (Focused && Enabled)
        {
            using (Pen pen = new Pen(Color.FromArgb(90, 169, 230), 1f))
            {
                pen.DashStyle = DashStyle.Dot;
                g.DrawRectangle(pen, textRect.X, 2, textRect.Width - 2, Height - (int)Math.Round(5 * scale));
            }
        }
    }

    private static GraphicsPath RoundedRect(Rectangle rect, int radius)
    {
        GraphicsPath path = new GraphicsPath();
        int d = radius * 2;
        path.AddArc(rect.X, rect.Y, d, d, 180, 90);
        path.AddArc(rect.Right - d, rect.Y, d, d, 270, 90);
        path.AddArc(rect.Right - d, rect.Bottom - d, d, d, 0, 90);
        path.AddArc(rect.X, rect.Bottom - d, d, d, 90, 90);
        path.CloseFigure();
        return path;
    }
}

// Modo oscuro de la ventana y de los controles comunes. Se compila junto con
// el resto de controles para hacer una sola llamada a Add-Type.
public static class ElvisDarkChrome
{
    [DllImport("dwmapi.dll", PreserveSig = true)]
    public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);

    [DllImport("uxtheme.dll", EntryPoint = "#135", SetLastError = true)]
    public static extern int SetPreferredAppMode(int appMode);

    [DllImport("uxtheme.dll", EntryPoint = "#136", SetLastError = true)]
    public static extern void FlushMenuThemes();

    [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)]
    public static extern int SetWindowTheme(IntPtr hWnd, string pszSubAppName, string pszSubIdList);

    public static void ApplyToWindow(IntPtr hwnd)
    {
        if (hwnd == IntPtr.Zero) { return; }
        int value = 1;
        // 20 = DWMWA_USE_IMMERSIVE_DARK_MODE (Windows 10 2004+); 19 en builds anteriores.
        if (DwmSetWindowAttribute(hwnd, 20, ref value, 4) != 0)
        {
            DwmSetWindowAttribute(hwnd, 19, ref value, 4);
        }
    }

    public static void ApplyDarkScrollbar(IntPtr hwnd)
    {
        if (hwnd == IntPtr.Zero) { return; }
        // "DarkMode_Explorer" hace que las barras de desplazamiento nativas de
        // los controles (FlowLayoutPanel, paneles con AutoScroll) se dibujen
        // oscuras. El control tambien necesita el modo oscuro inmersivo en su
        // propio handle; si solo se activa en el formulario la barra sigue clara.
        ApplyToWindow(hwnd);
        SetWindowTheme(hwnd, "DarkMode_Explorer", null);
    }
}
'@

    $references = @()
    try { $references += [System.Windows.Forms.Form].Assembly.Location } catch { }
    try { $references += [System.Drawing.Bitmap].Assembly.Location } catch { }
    try { $references += [System.Linq.Enumerable].Assembly.Location } catch { }

    Add-Type -TypeDefinition $code -ReferencedAssemblies $references -Language CSharp
}

function Initialize-DarkChrome {
    # ElvisDarkChrome se compila dentro de Initialize-UiTypes: una sola llamada
    # a Add-Type en lugar de dos (ahorra ~250 ms en cada arranque).
    if ('ElvisDarkChrome' -as [type]) { return }
    Initialize-UiTypes
}

function Enable-DarkAppMode {
    # Pone el proceso en modo oscuro para que los controles comunes (barras de
    # desplazamiento, listas desplegables, menus) se dibujen acordes a la UI.
    try {
        Initialize-DarkChrome
        [void][ElvisDarkChrome]::SetPreferredAppMode(1)
        [ElvisDarkChrome]::FlushMenuThemes()
    } catch { }
}

function Enable-DarkWindowTitle {
    param([System.Windows.Forms.Form]$Form)

    try {
        Initialize-DarkChrome

        # Oscurece la barra de titulo y el borde de la ventana (DWM).
        if ($Form.IsHandleCreated) { [ElvisDarkChrome]::ApplyToWindow($Form.Handle) }
        $Form.Add_HandleCreated({
            param($sender, $eventArgs)
            try { [ElvisDarkChrome]::ApplyToWindow($sender.Handle) } catch { }
        })
    } catch { }
}

function Enable-DarkScrollbar {
    param([System.Windows.Forms.Control]$Control)

    # Aplica el tema "DarkMode_Explorer" a un control desplazable para que su
    # barra de desplazamiento nativa se dibuje oscura. La ventana principal ya
    # debe tener activo el modo oscuro inmersivo (Enable-DarkWindowTitle).
    try {
        if (-not $Control) { return }

        $apply = {
            param($sender, $eventArgs)
            try {
                [ElvisDarkChrome]::ApplyDarkScrollbar($sender.Handle)
                $sender.Invalidate()
            } catch { }
        }

        if ($Control.IsHandleCreated) {
            [ElvisDarkChrome]::ApplyDarkScrollbar($Control.Handle)
            $Control.Invalidate()
        } else {
            # Las pestanas no seleccionadas aun no tienen handle cuando se
            # muestra la ventana; se aplica el tema en cuanto se crea.
            $Control.Add_HandleCreated($apply)
        }

        # Al cambiar de pestana el control se vuelve visible y Windows puede
        # volver a dibujar la barra con el tema claro; se reaplica el tema.
        $Control.Add_VisibleChanged($apply)
    } catch { }
}

function Get-UiImage {
    param([string]$Path)

    try {
        if ([System.IO.Path]::GetExtension($Path).ToLowerInvariant() -eq '.ico') {
            $icon = New-Object System.Drawing.Icon -ArgumentList $Path
            try { return $icon.ToBitmap() } finally { $icon.Dispose() }
        }

        $bytes = [System.IO.File]::ReadAllBytes($Path)
        $stream = New-Object System.IO.MemoryStream
        try {
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Position = 0
            $image = [System.Drawing.Image]::FromStream($stream)
            # Se copia a un Bitmap propio: la imagen original queda ligada al
            # stream y no se puede liberar mientras viva.
            $copy = New-Object System.Drawing.Bitmap($image)
            $image.Dispose()
            return $copy
        } finally {
            $stream.Dispose()
        }
    } catch {
        return $null
    }
}

function Get-UiProgramIcon {
    param($File)

    if ($File.icon) {
        $iconPath = Resolve-LocalPath $File.icon
        # Cache en memoria: el listado de desarrolladores tiene 107 iconos y se
        # reconstruye al filtrar o refrescar.
        if ($null -eq $script:UiIconCache) { $script:UiIconCache = @{} }
        $cacheKey = $iconPath.ToLowerInvariant()
        if ($script:UiIconCache.ContainsKey($cacheKey)) { return $script:UiIconCache[$cacheKey] }
        if (Test-Path -LiteralPath $iconPath -PathType Leaf) {
            $image = Get-UiImage -Path $iconPath
            if ($image) {
                $script:UiIconCache[$cacheKey] = $image
                return $image
            }
        }
    }

    $installed = Resolve-InstalledPath -File $File
    if ($installed) {
        try {
            $icon = [System.Drawing.Icon]::ExtractAssociatedIcon($installed)
            if ($icon) { return $icon.ToBitmap() }
        } catch { }
    }
    return $null
}

function Get-UiBadgeColor {
    param($File)

    $value = [string]$File.badgeColor
    if ($value -match '^#[0-9A-Fa-f]{6}$') {
        try { return [System.Drawing.ColorTranslator]::FromHtml($value) } catch { }
    }

    $palette = @{
        'python'    = '#3776AB'
        'notepadpp' = '#3E9A2E'
        '7zip'      = '#1E88E5'
        'git'       = '#F05033'
        'vlc'       = '#FF7A00'
    }
    $key = ([string]$File.id).ToLowerInvariant()
    if ($palette.ContainsKey($key)) {
        return [System.Drawing.ColorTranslator]::FromHtml($palette[$key])
    }
    return [System.Drawing.Color]::FromArgb(88, 101, 242)
}

function New-ProgramModels {
    param(
        $Config,
        [string[]]$SelectedIds = @(),
        [hashtable]$StatusMap = @{},
        [object[]]$Entries = @(),
        [hashtable]$InstalledIds = @{}
    )

    $models = New-Object 'System.Collections.Generic.List[ElvisProgram]'

    # Con -Entries se modela el listado de desarrolladores (sin rutas locales:
    # el estado instalado llega en -InstalledIds desde winget list).
    $useEntries = $PSBoundParameters.ContainsKey('Entries')
    $source = if ($useEntries) { @($Entries) } else { @($Config.files) }

    foreach ($file in $source) {
        $model = New-Object ElvisProgram
        $model.Id = $file.id
        $model.Name = $file.name
        $model.Category = $file.category
        $model.BadgeText = $file.badgeText
        $model.BadgeColor = Get-UiBadgeColor -File $file
        $model.Icon = Get-UiProgramIcon -File $file
        $model.Selected = ($SelectedIds -contains $file.id)
        if ($useEntries) {
            $model.Installed = $InstalledIds.ContainsKey(([string]$file.wingetId).ToLowerInvariant())
        } else {
            $model.Installed = [bool](Resolve-InstalledPath -File $file)
        }

        if ($StatusMap -and $StatusMap.ContainsKey($file.id)) {
            $model.Status = [string]$StatusMap[$file.id].Text
            $model.StatusKind = [int]$StatusMap[$file.id].Kind
        } else {
            $model.Status = if ($model.Installed) { 'Instalado' } else { 'No instalado' }
            $model.StatusKind = if ($model.Installed) { 1 } else { 0 }
        }

        $models.Add($model)
    }

    return ,$models
}

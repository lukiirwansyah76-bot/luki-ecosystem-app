CREATE OR REPLACE FUNCTION public.marketplace_admin_list_products()
RETURNS TABLE (
  product_id uuid,
  seller_id uuid,
  seller_email text,
  title text,
  description text,
  product_type text,
  price numeric,
  currency text,
  status text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF (auth.jwt()->>'email') IS DISTINCT FROM 'lukiirwansyah76@gmail.com' THEN
    RAISE EXCEPTION 'Akses admin ditolak';
  END IF;

  RETURN QUERY
  SELECT p.id, p.seller_id, u.email::text,
         p.title, p.description, p.product_type,
         p.price::numeric, COALESCE(p.currency, 'IDR'),
         p.status
  FROM public.marketplace_products p
  LEFT JOIN auth.users u ON u.id = p.seller_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.marketplace_admin_set_product_status(
  p_product_id uuid,
  p_decision text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF (auth.jwt()->>'email') IS DISTINCT FROM 'lukiirwansyah76@gmail.com' THEN
    RAISE EXCEPTION 'Akses admin ditolak';
  END IF;

  IF p_decision NOT IN ('active', 'rejected') THEN
    RAISE EXCEPTION 'Keputusan tidak valid';
  END IF;

  UPDATE public.marketplace_products
  SET status = p_decision
  WHERE id = p_product_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Produk tidak ditemukan';
  END IF;

  RETURN 'Status produk berhasil diperbarui: ' || p_decision;
END;
$$;

REVOKE ALL ON FUNCTION public.marketplace_admin_list_products() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.marketplace_admin_set_product_status(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.marketplace_admin_list_products() TO authenticated;
GRANT EXECUTE ON FUNCTION public.marketplace_admin_set_product_status(uuid,text) TO authenticated;
